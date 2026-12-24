import { Bot } from "../rules/bot";
import { winnerOf } from "../rules/match";
import { TICK_RATE, type Turn } from "../rules/needle";
import { Round, type RoundEvent } from "../rules/round";
import {
  cleanName, DEFAULT_OPTIONS, encodeNeedle, encodeSegment, LEVELS, SEATS, TARGETS,
  type ClientMessage, type Options, type Phase, type RoomMessage, type ServerMessage,
} from "./protocol";

/** One connected browser. */
export interface Peer {
  send(text: string): void;
  close(): void;
}

interface Member {
  peer: Peer;
  token: string;
  /** The number of messages since the last check. */
  messages: number;
}

interface Seat {
  name: string;
  /** The browser that owns the seat. A bot has no owner. */
  owner: string | null;
  score: number;
  awaySince: number | null;
}

/** The inputs of one player that wait for their tick. */
interface Queue { waiting: { k: number; v: Turn }[]; ack: number }

const COUNTDOWN = 2.6 * TICK_RATE;
const ROUND_PAUSE = 2.8 * TICK_RATE;
const MATCH_PAUSE = 45 * TICK_RATE;
const SNAPSHOT_TICKS = 2;
const MEMBER_LIMIT = 12;
const MESSAGES_PER_SECOND = 200;
/** A browser that loses its connection keeps its seat in the lobby for this time, in milliseconds. */
const SEAT_KEPT = 15_000;
const EMPTY_LIMIT = 60_000;
const IDLE_LIMIT = 30 * 60_000;
/** A browser can send an input early by this number of ticks at most. */
const EARLY_LIMIT = 30;

/**
 * One game room. It runs the match and decides everything.
 * It does not know how the messages travel, so it runs in the server and also in the browser for a game on one device.
 */
export class Room {
  private members: Member[] = [];
  private seats: (Seat | null)[] = Array(SEATS).fill(null);
  private options: Options = { ...DEFAULT_OPTIONS };
  private phase: Phase = "lobby";
  private host = "";
  private tick = 0;
  private phaseEnd = 0;
  private paused = false;
  private winner: number | null = null;

  private round: Round | null = null;
  /** The seat of each needle in the round. */
  private players: number[] = [];
  private bots: Bot[] = [];
  private queues: Queue[] = [];
  private events: RoundEvent[] = [];

  private last: number | null = null;
  private debt = 0;
  private emptySince: number;
  private activeAt: number;
  private floodCheck = 0;
  private changed = false;

  /** `solo` is true for a game on one device. That game can pause. */
  constructor(private readonly now: () => number, private readonly solo = false) {
    this.emptySince = this.activeAt = now();
  }

  /** True when the room needs an update on each tick. */
  get busy(): boolean { return this.phase !== "lobby" && this.members.length > 0; }

  /** True when nobody uses the room. The server then deletes it. */
  get expired(): boolean {
    const now = this.now();
    if (this.solo) return false;
    return this.members.length === 0 ? now - this.emptySince > EMPTY_LIMIT : now - this.activeAt > IDLE_LIMIT;
  }

  closeAll(): void {
    for (const m of [...this.members]) {
      this.send(m, { t: "bye", reason: "closed" });
      m.peer.close();
      this.disconnect(m.peer);
    }
  }

  // Messages

  receive(peer: Peer, data: unknown): void {
    const member = this.members.find((m) => m.peer === peer);
    if (member && ++member.messages > MESSAGES_PER_SECOND) {
      if (member.messages === MESSAGES_PER_SECOND + 1) {
        this.send(member, { t: "bye", reason: "flood" });
        peer.close();
        this.disconnect(peer);
      }
      return;
    }
    const message = parse(data);
    if (!message) return;
    if (message.t === "join") { if (!member) this.join(peer, message.name, message.token); return; }
    if (!member) return;
    if (message.t === "ping") { this.send(member, { t: "pong", c: message.c, k: this.tick }); return; }
    this.activeAt = this.now();
    if (message.t === "i") { this.queueInput(member, message.s, message.k, message.v); return; }
    this.handle(member, message);
    this.publish();
  }

  private handle(m: Member, message: Exclude<ClientMessage, { t: "join" | "ping" | "i" }>): void {
    const isHost = m.token === this.host, inLobby = this.phase === "lobby";
    const owns = (s: number) => this.seats[s]?.owner === m.token;
    switch (message.t) {
      case "addPlayer":
        if (inLobby && !this.seats[message.s]) this.seats[message.s] = { name: "", owner: m.token, score: 0, awaySince: null };
        break;
      case "leaveSeat": if (inLobby && owns(message.s)) this.seats[message.s] = null; break;
      case "name": if (owns(message.s)) this.seats[message.s]!.name = cleanName(message.name); break;
      case "move":
        if (inLobby && owns(message.s) && message.to < SEATS && !this.seats[message.to]) {
          this.seats[message.to] = this.seats[message.s]!;
          this.seats[message.s] = null;
        }
        break;
      case "bot":
        if (!isHost || !inLobby || message.s >= SEATS) break;
        if (message.on && !this.seats[message.s]) this.seats[message.s] = { name: "", owner: null, score: 0, awaySince: null };
        else if (!message.on && this.seats[message.s]?.owner === null) this.seats[message.s] = null;
        break;
      case "options": if (isHost && inLobby) this.options = message.options; break;
      case "start": if (isHost && inLobby && this.seats.filter(Boolean).length >= 2) this.startMatch(); break;
      case "lobby": if (isHost && !inLobby) this.openLobby(); break;
      case "pause": if (this.solo) this.paused = message.on; break;
    }
    this.changed = true;
  }

  // People

  private join(peer: Peer, name: string, token: string): void {
    // The same browser can open the room again, for example after a network error.
    const old = this.members.find((m) => m.token === token);
    if (old) { this.send(old, { t: "bye", reason: "moved" }); old.peer.close(); this.members = this.members.filter((m) => m !== old); }
    const member: Member = { peer, token, messages: 0 };
    if (this.members.length >= MEMBER_LIMIT) {
      this.send(member, { t: "bye", reason: "full" });
      peer.close();
      return;
    }
    this.members.push(member);
    this.activeAt = this.now();
    if (!this.members.some((m) => m.token === this.host)) this.host = token;
    let returns = false;
    for (const s of this.seats) if (s?.owner === token) { s.awaySince = null; returns = true; }
    if (!returns && this.phase === "lobby") this.takeSeat(token, cleanName(name));
    this.names.set(token, cleanName(name));
    this.changed = true;
    this.publish();
    if (this.round && this.phase !== "lobby") this.send(member, this.roundMessage());
  }

  /** The name of each browser. A person who waits for the next match gets a seat with this name. */
  private names = new Map<string, string>();

  private takeSeat(token: string, name: string): void {
    const free = this.seats.indexOf(null);
    if (free >= 0) this.seats[free] = { name, owner: token, score: 0, awaySince: null };
  }

  disconnect(peer: Peer): void {
    const member = this.members.find((m) => m.peer === peer);
    if (!member) return;
    this.members = this.members.filter((m) => m !== member);
    for (const s of this.seats) if (s?.owner === member.token) s.awaySince = this.now();
    if (this.host === member.token) this.host = this.members[0]?.token ?? "";
    if (this.members.length === 0) this.emptySince = this.now();
    this.changed = true;
    this.publish();
  }

  // Match

  private startMatch(): void {
    for (const s of this.seats) if (s) s.score = 0;
    this.winner = null;
    this.startRound();
  }

  private startRound(): void {
    this.players = this.seats.flatMap((s, i) => (s ? [i] : []));
    this.round = new Round(this.players.length, this.options.fancy);
    this.bots = this.players.map(() => new Bot(this.options.level));
    this.queues = this.players.map(() => ({ waiting: [], ack: this.tick }));
    this.events = [];
    this.winner = null;
    this.phase = "countdown";
    this.phaseEnd = this.tick + COUNTDOWN;
    this.changed = true;
    this.publish();
    this.broadcast(this.roundMessage());
  }

  private openLobby(): void {
    this.phase = "lobby";
    this.round = null;
    this.paused = false;
    this.winner = null;
    const present = new Set(this.members.map((m) => m.token));
    this.seats = this.seats.map((s) => (s && (s.owner === null || present.has(s.owner)) ? { ...s, score: 0 } : null));
    // People who came during the match get the free seats.
    for (const m of this.members) {
      if (!this.seats.some((s) => s?.owner === m.token)) this.takeSeat(m.token, this.names.get(m.token) ?? "");
    }
  }

  private queueInput(m: Member, seat: number, k: number, v: Turn): void {
    const player = this.players.indexOf(seat);
    if (!this.round || player < 0 || this.seats[seat]?.owner !== m.token) return;
    const queue = this.queues[player]!;
    const previous = queue.waiting.at(-1)?.k ?? queue.ack;
    if (k <= previous || k > this.tick + EARLY_LIMIT || queue.waiting.length > EARLY_LIMIT) return;
    queue.waiting.push({ k, v });
  }

  /** Runs all ticks that are due. The server calls this function many times each second. */
  update(): void {
    const now = this.now();
    if (now - this.floodCheck > 1000) {
      this.floodCheck = now;
      for (const m of this.members) m.messages = 0;
    }
    const elapsed = this.last === null ? 0 : now - this.last;
    this.last = now;
    if (this.phase === "lobby") {
      this.debt = 0;
      this.seats.forEach((s, i) => {
        if (s?.awaySince != null && now - s.awaySince > SEAT_KEPT) { this.seats[i] = null; this.changed = true; }
      });
    } else if (!this.paused && this.members.length > 0) {
      // After a long interruption, the room does not try to run all of the lost ticks.
      this.debt = Math.min(this.debt + (elapsed * TICK_RATE) / 1000, 15);
      // The names of the phases change during the loop.
      while (this.debt >= 1 && (this.phase as Phase) !== "lobby") { this.debt--; this.step(); }
    }
    this.publish();
  }

  private step(): void {
    this.tick++;
    const round = this.round!;
    if (this.phase === "countdown" || this.phase === "playing") this.applyInputs(round);
    if (this.phase === "countdown" && this.tick >= this.phaseEnd) {
      this.phase = "playing";
      this.changed = true;
    } else if (this.phase === "playing") {
      round.step();
      const events = round.takeEvents();
      for (const event of events) this.score(event);
      this.events.push(...events);
      if (round.finished || this.tick % SNAPSHOT_TICKS === 0) this.sendSnapshot(round);
    } else if (this.phase === "roundOver" && this.tick >= this.phaseEnd) {
      this.startRound();
    } else if (this.phase === "matchOver" && this.tick >= this.phaseEnd) {
      this.openLobby();
      this.changed = true;
    }
  }

  /** Each player can change the direction one time in each tick, so a short key press is not lost. */
  private applyInputs(round: Round): void {
    this.players.forEach((seat, i) => {
      const s = this.seats[seat]!, queue = this.queues[i]!;
      if (s.owner === null || s.awaySince !== null) {
        queue.waiting = [];
        if (this.phase === "playing" && round.needles[i]!.alive) round.setInput(i, this.bots[i]!.decide(i, round));
      } else if (queue.waiting[0] && queue.waiting[0].k <= this.tick) {
        const { k, v } = queue.waiting.shift()!;
        queue.ack = k;
        round.setInput(i, v);
      }
    });
  }

  private score(event: RoundEvent): void {
    if (event.e === "scored") {
      this.seats[this.players[event.p]!]!.score++;
      this.changed = true;
    } else if (event.e === "finished") {
      const winner = winnerOf(this.players.map((s) => this.seats[s]!.score), this.options.target);
      this.phase = winner === null ? "roundOver" : "matchOver";
      this.phaseEnd = this.tick + (winner === null ? ROUND_PAUSE : MATCH_PAUSE);
      const player = winner ?? event.survivor;
      this.winner = player === null ? null : this.players[player]!;
      this.changed = true;
    }
  }

  // Output

  private sendSnapshot(round: Round): void {
    this.broadcast({
      t: "s", k: this.tick, n: this.wireNeedles(round), g: round.takeSegments().map(encodeSegment), e: this.events,
      l: Math.round(round.lampOut * 100) / 100,
    });
    this.events = [];
  }

  private wireNeedles(round: Round) {
    return round.needles.map((n, i) => encodeNeedle(n, round.open[i]!, this.queues[i]!.ack));
  }

  private roundMessage(): ServerMessage {
    const round = this.round!;
    const waiting = this.phase === "countdown";
    return {
      t: "round", k: this.tick, start: waiting ? this.phaseEnd : 0, players: this.players, n: this.wireNeedles(round),
      g: [...round.segments.values()].map(encodeSegment), b: round.buttons, l: round.lampOut,
    };
  }

  /** Tells all browsers about a change of the seats, the options, or the phase. */
  private publish(): void {
    if (!this.changed) return;
    this.changed = false;
    const seats = this.seats.map((s) => s && { name: s.name, bot: s.owner === null, away: s.awaySince !== null, score: s.score });
    for (const m of this.members) {
      const mine = this.seats.flatMap((s, i) => (s?.owner === m.token ? [i] : []));
      const message: RoomMessage = {
        t: "room", phase: this.phase, seats, options: this.options, mine, host: m.token === this.host,
        people: this.members.length, paused: this.paused, winner: this.winner,
      };
      this.send(m, message);
    }
  }

  private broadcast(message: ServerMessage): void {
    const text = JSON.stringify(message);
    for (const m of [...this.members]) this.sendText(m.peer, text);
  }

  private send(m: Member, message: ServerMessage): void { this.sendText(m.peer, JSON.stringify(message)); }

  private sendText(peer: Peer, text: string): void {
    // A closed connection throws an error. The close event then removes the member.
    try { peer.send(text); } catch { /* The connection is closed. */ }
  }
}

/** Reads a message and checks each value, because any program can send data to the server. */
function parse(data: unknown): ClientMessage | null {
  if (typeof data !== "string" || data.length > 2000) return null;
  let m: Record<string, unknown>;
  try { m = JSON.parse(data); } catch { return null; }
  if (typeof m !== "object" || m === null) return null;
  const seat = (x: unknown): x is number => Number.isInteger(x) && (x as number) >= 0 && (x as number) < SEATS;
  switch (m.t) {
    case "join":
      return typeof m.token === "string" && /^[\w-]{8,64}$/.test(m.token) ? { t: "join", name: cleanName(m.name), token: m.token } : null;
    case "start": case "lobby": return { t: m.t };
    case "addPlayer": return seat(m.s) ? { t: "addPlayer", s: m.s } : null;
    case "leaveSeat": return seat(m.s) ? { t: "leaveSeat", s: m.s } : null;
    case "move": return seat(m.s) && seat(m.to) ? { t: "move", s: m.s, to: m.to } : null;
    case "name": return seat(m.s) ? { t: "name", s: m.s, name: cleanName(m.name) } : null;
    case "bot": return seat(m.s) ? { t: "bot", s: m.s, on: m.on === true } : null;
    case "pause": return { t: "pause", on: m.on === true };
    case "options": {
      const o = m.options as Partial<Options> | null;
      if (!o || typeof o.fancy !== "boolean" || !TARGETS.includes(o.target as never) || !LEVELS.includes(o.level as never)) return null;
      return { t: "options", options: { fancy: o.fancy, target: o.target!, level: o.level! } };
    }
    case "i": return seat(m.s) && Number.isInteger(m.k) && (m.v === -1 || m.v === 0 || m.v === 1) ? { t: "i", s: m.s, k: m.k as number, v: m.v } : null;
    case "ping": return typeof m.c === "number" ? { t: "ping", c: m.c } : null;
    default: return null;
  }
}
