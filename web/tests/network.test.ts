import { describe, expect, it } from "vitest";
import { Game } from "../src/client/game";
import type { Turn } from "../src/rules/needle";
import { Random } from "../src/rules/random";
import type { ServerMessage } from "../src/room/protocol";
import { Room } from "../src/room/room";

/** Runs a room and one browser with a simulated network. All times are in milliseconds. */
function simulate(delay: number, jitter: number, seconds: number) {
  let time = 1000;
  const random = new Random(5), room = new Room(() => time);
  const toServer: { at: number; text: string }[] = [], toBrowser: { at: number; text: string }[] = [];
  // A WebSocket keeps the order of the messages, so a late message also delays the next one.
  const post = (line: typeof toServer, text: string) =>
    line.push({ at: Math.max(line.at(-1)?.at ?? 0, time + delay + random.next() * jitter), text });
  const game = new Game((m) => post(toServer, JSON.stringify(m)), { event() {}, threads() {}, redraw() {} }, false);
  const peer = { send: (text: string) => { post(toBrowser, text); }, close() {} };
  const say = (m: object) => room.receive(peer, JSON.stringify(m));
  say({ t: "join", name: "", token: "aaaaaaaa" });
  say({ t: "bot", s: 1, on: true });
  say({ t: "options", options: { fancy: false, target: 30, level: "hard" } });
  say({ t: "start" });

  const shown = new Map<number, { x: number; y: number }>();
  const errors: number[] = [], steps: number[] = [];
  let turn: Turn = 0, last: { x: number; y: number; round: unknown } | null = null, change = 0;
  for (let frame = 0; frame < seconds * 60; frame++) {
    time += 1000 / 60;
    while (toServer[0] && toServer[0].at <= time) room.receive(peer, toServer.shift()!.text);
    room.update();
    while (toBrowser[0] && toBrowser[0].at <= time) {
      const m = JSON.parse(toBrowser.shift()!.text) as ServerMessage;
      if (m.t === "round") shown.clear();
      game.receive(m, time);
      // Compare the true position with the position that the browser showed for the same tick.
      const past = m.t === "s" ? shown.get(m.k) : undefined;
      if (m.t === "s" && past && game.round!.needles[0]!.alive) errors.push(Math.hypot((m.n[0]![0] as number) - past.x, (m.n[0]![1] as number) - past.y));
    }
    if (frame % 60 === 0) game["send"]({ t: "ping", c: time });
    game.update(time);
    if (frame >= change) { turn = random.integer(-1, 1) as Turn; change = frame + random.integer(4, 30); }
    game.steer(0, turn);
    const n = game.needles()[0];
    if (!n || !game.round || game.countdown > 0 || !n.state.alive) { last = null; continue; }
    const tick = game["view"] as number;
    shown.set(Math.round(tick), { x: n.x, y: n.y });
    if (last && last.round === game.round.players) steps.push(Math.hypot(n.x - last.x, n.y - last.y));
    last = { x: n.x, y: n.y, round: game.round.players };
  }
  errors.sort((a, b) => a - b);
  return { median: errors[Math.floor(errors.length / 2)]!, high: errors[Math.floor(errors.length * 0.95)]!, step: Math.max(...steps), count: errors.length };
}

describe("prediction of the own needle", () => {
  it.each([[0, 0], [25, 10], [80, 25], [140, 40]])("agrees with the server at a delay of %i ms and a jitter of %i ms", (delay, jitter) => {
    const result = simulate(delay, jitter, 45);
    console.log(delay, jitter, result);
    expect(result.count).toBeGreaterThan(200);
    // A needle moves 2.2 units in one tick, and its thread is 8 units wide.
    expect(result.median).toBeLessThan(2);
    expect(result.high).toBeLessThan(6);
    // The needle must not jump on the screen.
    expect(result.step).toBeLessThan(9);
  });
});
