import {
  advance, crossHem, radiusOf, sews, TICK_RATE, type Segment, type Turn,
} from "../rules/needle";
import type { Button, RoundEvent } from "../rules/round";
import {
  decodeNeedle, decodeSegment, type ClientMessage, type NeedleState, type RoomMessage, type RoundMessage, type ServerMessage,
  type SnapshotMessage,
} from "../room/protocol";

/** One point of a predicted path. `radius` is 0 where the needle leaves no thread. */
export interface PathPoint { x: number; y: number; radius: number; jump: boolean; travelled: number }

/** What the renderer draws for one needle. */
export interface NeedleView {
  seat: number;
  mine: boolean;
  state: NeedleState;
  x: number;
  y: number;
  angle: number;
  /** The thread from the last complete part to the needle. */
  path: PathPoint[];
}

export interface GameEvents {
  event(event: RoundEvent, seat: (player: number) => number, removed: Segment[]): void;
  threads(added: Segment[]): void;
  redraw(): void;
}

interface RoundState {
  k: number;
  start: number;
  players: number[];
  needles: NeedleState[];
  segments: Map<number, Segment>;
  buttons: Map<number, Button>;
  lampOut: number;
  finished: boolean;
}

/** The view never goes more than this number of ticks past the last snapshot. */
const PREDICTION_LIMIT = 24;
const SAMPLES = 60;

/**
 * Keeps a copy of the round in the browser.
 * The server sends the true state 30 times each second. That state is always some milliseconds old.
 * The game moves all needles forward from that state to the present time, with the same rules as the server.
 * The own needle therefore reacts immediately to a key.
 */
export class Game {
  room: RoomMessage | null = null;
  round: RoundState | null = null;
  /** The tick that the player sees now. */
  private view = 0;
  private lastFrame = 0;
  private samples: number[] = [];
  private delays: number[] = [];
  /** The inputs that the server has not used yet, for each seat. */
  private inputs = new Map<number, { k: number; v: Turn }[]>();
  private held = new Map<number, Turn>();
  /** The difference between the old and the new prediction. It fades, so a correction does not look like a jump. */
  private errors: { x: number; y: number }[] = [];

  constructor(private readonly send: (m: ClientMessage) => void, private readonly events: GameEvents, private readonly solo: boolean) {}

  /** The round trip time in milliseconds. */
  get delay(): number { return this.delays.length ? Math.min(...this.delays) : 0; }

  receive(m: ServerMessage, now: number): void {
    if (m.t === "room") {
      if (this.room?.paused && !m.paused) this.samples = [];
      this.room = m;
      if (m.phase === "lobby" && this.round) { this.round = null; this.events.redraw(); }
    } else if (m.t === "pong") {
      this.delays = [...this.delays.slice(-7), now - m.c];
      if (m.k > 0 && this.round && !this.round.finished) this.sample(m.k, now);
    } else if (m.t === "round") this.begin(m, now);
    else if (m.t === "s") this.apply(m, now);
  }

  private sample(k: number, now: number): void {
    this.samples.push(k - (now * TICK_RATE) / 1000);
    if (this.samples.length > SAMPLES) this.samples.shift();
  }

  /** The tick at which an input that leaves now reaches the server. */
  private target(now: number): number {
    if (this.samples.length === 0) return this.view;
    // The snapshot with the shortest delay gives the best estimate of the clock.
    const margin = this.solo ? 1 : 2;
    return (now * TICK_RATE) / 1000 + Math.max(...this.samples) + (this.delay * TICK_RATE) / 1000 + margin;
  }

  private begin(m: RoundMessage, now: number): void {
    this.round = {
      k: m.k, start: m.start, players: m.players, needles: m.n.map(decodeNeedle),
      segments: new Map(m.g.map((g) => [g[0]!, decodeSegment(g)])),
      buttons: new Map(m.b.map((b) => [b.id, b])), lampOut: m.l, finished: false,
    };
    this.errors = m.n.map(() => ({ x: 0, y: 0 }));
    this.inputs.clear();
    this.samples = [];
    this.sample(m.k, now);
    this.view = this.target(now);
    this.lastFrame = now;
    this.events.redraw();
    // A key that is down since the last round must work immediately.
    for (const [seat, turn] of this.held) if (turn !== 0) this.stamp(seat, turn);
  }

  private apply(m: SnapshotMessage, now: number): void {
    const round = this.round;
    if (!round || m.k <= round.k) return;
    this.sample(m.k, now);
    const before = this.needles();
    round.k = m.k;
    round.lampOut = m.l;
    round.needles = m.n.map(decodeNeedle);
    round.needles.forEach((n, i) => {
      const seat = round.players[i]!;
      const waiting = this.inputs.get(seat);
      if (waiting) this.inputs.set(seat, waiting.filter((x) => x.k > n.ack));
    });

    const added = m.g.map(decodeSegment);
    for (const s of added) round.segments.set(s.id, s);
    let redraw = false;
    for (const event of m.e) {
      let removed: Segment[] = [];
      if (event.e === "fell") round.buttons.set(event.b.id, event.b);
      else if (event.e === "picked") round.buttons.delete(event.id);
      else if (event.e === "ripped") {
        removed = event.ids
          ? event.ids.flatMap((id) => round.segments.get(id) ?? [])
          : [...round.segments.values()].filter((s) => s.id < event.before);
        for (const s of removed) round.segments.delete(s.id);
        redraw = true;
      } else if (event.e === "finished") round.finished = true;
      this.events.event(event, (p) => round.players[p]!, removed);
    }
    if (redraw) this.events.redraw(); else this.events.threads(added);

    const after = this.needles();
    before.forEach((old, i) => {
      const next = after[i]!, error = this.errors[i]!;
      const x = old.x - next.x + error.x, y = old.y - next.y + error.y;
      const large = Math.hypot(x, y) > 45 || !next.state.alive;
      this.errors[i] = large ? { x: 0, y: 0 } : { x, y };
    });
  }

  // Input

  steer(seat: number, turn: Turn): void {
    if (this.held.get(seat) === turn) return;
    this.held.set(seat, turn);
    this.stamp(seat, turn);
  }

  private stamp(seat: number, v: Turn): void {
    const round = this.round;
    if (!round || round.finished || !round.players.includes(seat)) return;
    const waiting = this.inputs.get(seat) ?? [];
    const k = Math.max(Math.floor(this.view) + 1, (waiting.at(-1)?.k ?? round.needles[round.players.indexOf(seat)]!.ack) + 1);
    waiting.push({ k, v });
    this.inputs.set(seat, waiting);
    this.send({ t: "i", s: seat, k, v });
  }

  // Time

  update(now: number): void {
    const dt = Math.min((now - this.lastFrame) / 1000, 0.25);
    this.lastFrame = now;
    const round = this.round;
    if (!round || this.room?.paused) return;
    const target = this.target(now);
    const error = target - (this.view + dt * TICK_RATE);
    // The view runs a little faster or slower until it agrees with the clock of the server.
    this.view = Math.abs(error) > 15 ? target : this.view + dt * TICK_RATE + error * Math.min(1, dt * 4);
    if (this.room?.phase !== "countdown") this.view = Math.min(this.view, Math.max(round.k, round.start) + PREDICTION_LIMIT);
    const fade = Math.exp(-dt / 0.07);
    for (const e of this.errors) { e.x *= fade; e.y *= fade; }
  }

  /** The seconds until the needles start to move. */
  get countdown(): number { return this.round ? Math.max(0, (this.round.start - this.view) / TICK_RATE) : 0; }

  /** Moves a copy of each needle from the last snapshot to the present view. */
  needles(): NeedleView[] {
    const round = this.round;
    if (!round) return [];
    const mine = this.room?.mine ?? [];
    return round.needles.map((base, i) => {
      const seat = round.players[i]!;
      const n: NeedleState = { ...base, effects: base.effects.map((e) => ({ ...e })) };
      const radius = () => (sews(n) ? radiusOf(n) : 0);
      const path: PathPoint[] = [];
      if (n.open) path.push({ x: n.open.x, y: n.open.y, radius: n.open.radius, jump: false, travelled: n.open.from });
      path.push({ x: n.x, y: n.y, radius: n.open ? n.open.radius : 0, jump: !n.open, travelled: n.travelled });
      let { x, y, angle } = n;
      if (n.alive && !round.finished) {
        const inputs = this.inputs.get(seat) ?? [];
        let next = 0;
        const first = Math.max(round.k, round.start);
        const end = Math.min(this.view, first + PREDICTION_LIMIT);
        for (let k = first + 1; k <= Math.ceil(end); k++) {
          if (next < inputs.length && inputs[next]!.k <= k) n.input = inputs[next++]!.v;
          const old = { x: n.x, y: n.y, angle: n.angle };
          advance(n, () => 1e6);
          const crossed = crossHem(n);
          // The last step is a part of a tick, so the movement is smooth on a screen with any refresh rate.
          const part = Math.min(1, end - (k - 1));
          x = crossed ? n.x : old.x + (n.x - old.x) * part;
          y = crossed ? n.y : old.y + (n.y - old.y) * part;
          angle = Math.abs(n.angle - old.angle) > 0.5 ? n.angle : old.angle + (n.angle - old.angle) * part;
          path.push({ x, y, radius: radius(), jump: crossed, travelled: n.travelled });
        }
        const error = this.errors[i]!;
        const predicted = path.length - (n.open ? 2 : 1);
        for (let j = path.length - predicted, step = 1; j < path.length; j++, step++) {
          path[j]!.x += (error.x * step) / predicted;
          path[j]!.y += (error.y * step) / predicted;
        }
        if (predicted > 0) { x += error.x; y += error.y; }
      }
      return { seat, mine: mine.includes(seat), state: n, x, y, angle, path };
    });
  }
}
