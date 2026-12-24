import { beforeEach, describe, expect, it } from "vitest";
import { cleanName, type ClientMessage, type RoomMessage, type RoundMessage, type ServerMessage, type SnapshotMessage } from "../src/room/protocol";
import { Room, type Peer } from "../src/room/room";

let time = 0;
let room: Room;

class Browser implements Peer {
  inbox: ServerMessage[] = [];
  closed = false;
  constructor(readonly token: string, name = "") { this.say({ t: "join", name, token }); }
  send(text: string) { if (this.closed) throw new Error("closed"); this.inbox.push(JSON.parse(text)); }
  close() { this.closed = true; }
  say(m: ClientMessage) { room.receive(this, JSON.stringify(m)); }
  leave() { this.closed = true; room.disconnect(this); }
  last<T extends ServerMessage["t"]>(t: T) { return this.inbox.findLast((m) => m.t === t) as Extract<ServerMessage, { t: T }>; }
  get room() { return this.last("room") as RoomMessage; }
}

function wait(seconds: number, until: () => boolean = () => false) {
  for (let i = 0; i < seconds * 60 && !until(); i++) { time += 1000 / 60; room.update(); }
}

beforeEach(() => { time = 1000; room = new Room(() => time); });

describe("room", () => {
  it("gives a seat to each person, and makes the first person the host", () => {
    const a = new Browser("aaaaaaaa", "Ana"), b = new Browser("bbbbbbbb", "Bo");
    expect(a.room.host).toBe(true);
    expect(b.room.host).toBe(false);
    expect(a.room.seats.map((s) => s?.name)).toEqual(["Ana", "Bo", undefined, undefined, undefined, undefined]);
    expect(b.room.mine).toEqual([1]);
  });

  it("lets only the host change the options, add bots, and start", () => {
    const a = new Browser("aaaaaaaa"), b = new Browser("bbbbbbbb");
    b.say({ t: "options", options: { fancy: false, target: 10, level: "hard" } });
    b.say({ t: "bot", s: 3, on: true });
    b.say({ t: "start" });
    expect(a.room.options.target).toBe(20);
    expect(a.room.seats[3]).toBe(null);
    expect(a.room.phase).toBe("lobby");
    a.say({ t: "options", options: { fancy: false, target: 10, level: "hard" } });
    a.say({ t: "bot", s: 3, on: true });
    a.say({ t: "start" });
    expect(b.room.options.target).toBe(10);
    expect(b.room.seats[3]?.bot).toBe(true);
    expect(b.room.phase).toBe("countdown");
  });

  it("does not start with one player", () => {
    const a = new Browser("aaaaaaaa");
    a.say({ t: "start" });
    expect(a.room.phase).toBe("lobby");
  });

  it("steers only the needle of the sender, at the requested tick", () => {
    const a = new Browser("aaaaaaaa"), b = new Browser("bbbbbbbb");
    a.say({ t: "start" });
    wait(3, () => a.room.phase === "playing");
    wait(0.1);
    const k = (a.last("s") as SnapshotMessage).k;
    b.say({ t: "i", s: 0, k: k + 5, v: 1 });
    a.say({ t: "i", s: 0, k: k + 10, v: 1 });
    const input = () => (a.last("s") as SnapshotMessage).n[0]![5];
    wait(5 / 60);
    expect(input()).toBe(0);
    wait(8 / 60);
    expect(input()).toBe(1);
    expect((a.last("s") as SnapshotMessage).n[0]![8]).toBe(k + 10);
  });

  it("keeps a short key press that arrives late", () => {
    const a = new Browser("aaaaaaaa"); new Browser("bbbbbbbb");
    a.say({ t: "start" });
    wait(3, () => a.room.phase === "playing");
    wait(0.2);
    const k = (a.last("s") as SnapshotMessage).k;
    const before = (a.last("s") as SnapshotMessage).n[0]![2];
    a.say({ t: "i", s: 0, k: k - 6, v: 1 });
    a.say({ t: "i", s: 0, k: k - 5, v: 0 });
    wait(0.1);
    const n = (a.last("s") as SnapshotMessage).n[0]!;
    expect(n[2]).toBeGreaterThan(before as number);
    expect(n[5]).toBe(0);
  });

  it("plays a complete match with bots and returns to the lobby", () => {
    const a = new Browser("aaaaaaaa");
    for (const s of [1, 2, 3]) a.say({ t: "bot", s, on: true });
    a.say({ t: "options", options: { fancy: true, target: 10, level: "easy" } });
    a.say({ t: "start" });
    wait(900, () => a.room.phase === "matchOver");
    expect(a.room.phase).toBe("matchOver");
    const scores = a.room.seats.flatMap((s) => (s ? [s.score] : []));
    expect(a.room.seats[a.room.winner!]!.score).toBe(Math.max(...scores));
    expect(Math.max(...scores)).toBeGreaterThanOrEqual(10);
    a.say({ t: "lobby" });
    expect(a.room.phase).toBe("lobby");
    expect(a.room.seats[0]?.score).toBe(0);
  });

  it("gives the browsers the same threads that the server has", () => {
    const a = new Browser("aaaaaaaa"); a.say({ t: "bot", s: 1, on: true }); a.say({ t: "bot", s: 2, on: true });
    a.say({ t: "start" });
    wait(3, () => a.room.phase === "playing");
    wait(6);
    const threads = new Set((a.last("round") as RoundMessage).g.map((g) => g[0]!));
    for (const m of a.inbox.slice(a.inbox.findLastIndex((x) => x.t === "round"))) {
      if (m.t !== "s") continue;
      for (const g of m.g) threads.add(g[0]!);
      for (const e of m.e) if (e.e === "ripped") { const gone = e.ids ?? [...threads].filter((id) => id < e.before); gone.forEach((id) => threads.delete(id)); }
    }
    const late = new Browser("cccccccc");
    const sent = new Set((late.last("round") as RoundMessage).g.map((g) => g[0]!));
    // The server can have complete threads that wait for the next snapshot.
    expect([...threads].filter((id) => !sent.has(id))).toEqual([]);
    expect(sent.size - threads.size).toBeLessThan(6);
  });

  it("lets a bot steer for a person without a connection, and returns the seat", () => {
    const a = new Browser("aaaaaaaa", "Ana"), b = new Browser("bbbbbbbb", "Bo");
    a.say({ t: "start" });
    a.leave();
    expect(b.room.host).toBe(true);
    expect(b.room.seats[0]).toMatchObject({ name: "Ana", away: true });
    const again = new Browser("aaaaaaaa", "Ana");
    expect(again.room.mine).toEqual([0]);
    expect(b.room.seats[0]?.away).toBe(false);
    expect(again.last("round")).toBeDefined();
  });

  it("frees the seat of a person who left the lobby", () => {
    const a = new Browser("aaaaaaaa"), b = new Browser("bbbbbbbb");
    b.leave();
    wait(10);
    expect(a.room.seats[1]).not.toBe(null);
    wait(6);
    expect(a.room.seats[1]).toBe(null);
  });

  it("gives a seat to a late person at the next lobby", () => {
    const a = new Browser("aaaaaaaa"); a.say({ t: "bot", s: 1, on: true });
    a.say({ t: "start" });
    const late = new Browser("cccccccc", "Cy");
    expect(late.room.mine).toEqual([]);
    a.say({ t: "lobby" });
    expect(late.room.mine).toEqual([2]);
    expect(late.room.seats[2]?.name).toBe("Cy");
  });

  it("supports several people on one device", () => {
    const a = new Browser("aaaaaaaa");
    a.say({ t: "addPlayer", s: 1 });
    a.say({ t: "move", s: 1, to: 5 });
    expect(a.room.mine).toEqual([0, 5]);
  });

  it("ignores wrong data, and closes a connection that sends too much", () => {
    const a = new Browser("aaaaaaaa"), b = new Browser("bbbbbbbb");
    for (const bad of ["", "{", "null", "[]", '{"t":"i"}', '{"t":"bot","s":99,"on":true}', '{"t":"options","options":{"fancy":true,"target":1,"level":"easy"}}', "x".repeat(5000)]) room.receive(a, bad);
    expect(a.room.options.target).toBe(20);
    for (let i = 0; i < 300; i++) b.say({ t: "ping", c: 1 });
    expect(b.closed).toBe(true);
    expect(a.closed).toBe(false);
  });

  it("expires after everybody leaves", () => {
    const a = new Browser("aaaaaaaa");
    wait(61);
    expect(room.expired).toBe(false);
    a.leave();
    time += 61_000;
    expect(room.expired).toBe(true);
  });

  it("cleans names", () => {
    expect(cleanName("  A\u0000na\n Maria Lopez-Garcia ")).toBe("A na Maria L");
    expect(cleanName(42)).toBe("");
  });
});
