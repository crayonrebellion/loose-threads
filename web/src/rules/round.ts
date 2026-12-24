import {
  advance, CLOTH, crossHem, has, radiusOf, sews, TICK, type Needle, type Segment, type Turn,
} from "./needle";
import { ALL_NOTIONS, info, type Notion } from "./notions";
import { Random } from "./random";

export interface Button {
  id: number;
  notion: Notion;
  x: number;
  y: number;
}

export type RoundEvent =
  | { e: "snapped"; p: number; x: number; y: number }
  | { e: "scored"; p: number }
  | { e: "fell"; b: Button }
  | { e: "picked"; p: number; id: number; notion: Notion; x: number; y: number }
  | { e: "crossed"; p: number; x: number; y: number; toX: number; toY: number }
  /** `ids` lists the threads that go away. Without it, all threads with an ID below `before` go away. */
  | { e: "ripped"; before: number; ids?: number[] }
  | { e: "finished"; survivor: number | null };

export const BUTTON_RADIUS = 21;
const BUTTON_LIMIT = 12;
const CELL = 40;
const COLUMNS = Math.ceil(CLOTH.width / CELL);
const ROWS = Math.ceil(CLOTH.height / CELL);

/** Returns the distance from a point to the line segment a-b. */
function distanceToSegment(x: number, y: number, s: Segment): number {
  const dx = s.bx - s.ax, dy = s.by - s.ay;
  const length = dx * dx + dy * dy;
  const t = length > 1e-6 ? Math.min(Math.max(((x - s.ax) * dx + (y - s.ay) * dy) / length, 0), 1) : 0;
  return Math.hypot(x - s.ax - dx * t, y - s.ay - dy * t);
}

/** One round on one piece of cloth. The room calls `step` at a fixed rate. */
export class Round {
  readonly needles: Needle[] = [];
  /** The thread that each needle sews at this moment. */
  readonly open: (Segment | null)[] = [];
  readonly buttons: Button[] = [];
  segments = new Map<number, Segment>();
  lampOut = 0;
  finished = false;
  elapsed = 0;

  private events: RoundEvent[] = [];
  private fresh: Segment[] = [];
  private grid: Segment[][] = Array.from({ length: COLUMNS * ROWS }, () => []);
  private random: Random;
  private untilButton = 1.5;
  private nextId = 1;

  constructor(players: number, private readonly fancy: boolean, seed = Random.seed()) {
    this.random = new Random(seed);
    for (let i = 0; i < players; i++) {
      this.needles.push(this.makeNeedle());
      this.open.push(null);
    }
  }

  takeEvents(): RoundEvent[] {
    const all = this.events;
    this.events = [];
    return all;
  }

  /** Returns the threads that became complete after the last call. */
  takeSegments(): Segment[] {
    const all = this.fresh;
    this.fresh = [];
    return all;
  }

  setInput(player: number, turn: Turn): void {
    this.needles[player]!.input = turn;
  }

  step(): void {
    if (this.finished) return;
    this.elapsed += TICK;
    this.needles.forEach((n, i) => { if (n.alive) this.move(n, i); });

    const lost = this.needles.flatMap((n, i) =>
      n.alive && this.isBlocked(n.x, n.y, radiusOf(n), i, n.travelled) ? [i] : []);
    for (const i of lost) {
      const n = this.needles[i]!;
      this.closeThread(i);
      n.alive = false;
      this.events.push({ e: "snapped", p: i, x: n.x, y: n.y });
    }
    for (const _ of lost) {
      this.needles.forEach((n, i) => { if (n.alive) this.events.push({ e: "scored", p: i }); });
    }

    if (this.fancy) this.updateButtons();
    this.lampOut = Math.max(0, this.lampOut - TICK);

    const living = this.needles.flatMap((n, i) => (n.alive ? [i] : []));
    if (living.length <= 1) {
      this.finished = true;
      this.events.push({ e: "finished", survivor: living[0] ?? null });
    }
  }

  private move(n: Needle, i: number): void {
    const { x, y, angle, travelled } = n;
    advance(n, () => this.random.between(170, 430));

    const radius = radiusOf(n);
    const sewing = sews(n);
    const open = this.open[i];
    if (open) {
      const length = open.to - open.from;
      const turned = Math.abs(n.angle - angle);
      if (!sewing || open.radius !== radius || length >= 24 || (length >= 5 && turned > 0) || turned > 0.5) {
        this.closeThread(i);
      } else {
        open.bx = n.x;
        open.by = n.y;
        open.to = n.travelled;
      }
    }
    if (sewing && !this.open[i]) {
      this.open[i] = { id: this.nextId++, ax: x, ay: y, bx: n.x, by: n.y, radius, owner: i, from: travelled, to: n.travelled };
    }

    const fromX = n.x, fromY = n.y;
    if (crossHem(n)) {
      this.closeThread(i);
      this.events.push({ e: "crossed", p: i, x: fromX, y: fromY, toX: n.x, toY: n.y });
    }
  }

  private closeThread(i: number): void {
    const open = this.open[i];
    if (!open) return;
    this.store(open);
    this.fresh.push(open);
    this.open[i] = null;
  }

  /** Tells if a needle at this position would hit a hem or a thread. */
  isBlocked(x: number, y: number, r: number, player: number, travelled: number): boolean {
    const n = this.needles[player]!;
    if (!has(n, "wrap") && (x < r || y < r || x > CLOTH.width - r || y > CLOTH.height - r)) return true;
    if (has(n, "thimble")) return false;

    // A needle always touches the thread directly behind it, so the test ignores that part.
    const touches = (s: Segment) =>
      !(s.owner === player && s.to > travelled - 3 * (r + s.radius)) && distanceToSegment(x, y, s) < r + s.radius;
    for (const open of this.open) if (open && touches(open)) return true;

    const x0 = Math.max(0, Math.floor((x - r) / CELL)), x1 = Math.min(COLUMNS - 1, Math.floor((x + r) / CELL));
    const y0 = Math.max(0, Math.floor((y - r) / CELL)), y1 = Math.min(ROWS - 1, Math.floor((y + r) / CELL));
    for (let row = y0; row <= y1; row++) {
      for (let column = x0; column <= x1; column++) {
        for (const s of this.grid[row * COLUMNS + column]!) if (touches(s)) return true;
      }
    }
    return false;
  }

  // Buttons

  private updateButtons(): void {
    this.untilButton -= TICK;
    if (this.untilButton <= 0) {
      this.dropButton();
      this.untilButton = this.random.between(1.4, 3.6);
    }
    this.needles.forEach((n, i) => {
      if (!n.alive) return;
      const reach = BUTTON_RADIUS + radiusOf(n);
      for (;;) {
        const index = this.buttons.findIndex((b) => Math.hypot(b.x - n.x, b.y - n.y) < reach);
        if (index < 0) return;
        const [b] = this.buttons.splice(index, 1) as [Button];
        this.events.push({ e: "picked", p: i, id: b.id, notion: b.notion, x: b.x, y: b.y });
        this.apply(b.notion, i);
      }
    });
  }

  private dropButton(): void {
    if (this.buttons.length >= BUTTON_LIMIT) return;
    for (let attempt = 0; attempt < 20; attempt++) {
      const { x, y } = this.randomPosition(60);
      if (this.needles.some((n) => n.alive && Math.hypot(n.x - x, n.y - y) < 110)) continue;
      if (this.buttons.some((b) => Math.hypot(b.x - x, b.y - y) < 70)) continue;
      const notion = ALL_NOTIONS[this.random.integer(0, ALL_NOTIONS.length - 1)]!;
      const b: Button = { id: this.nextId++, notion, x, y };
      this.buttons.push(b);
      this.events.push({ e: "fell", b });
      return;
    }
  }

  apply(notion: Notion, player: number): void {
    const { effect, audience, duration } = info(notion);
    if (effect) {
      this.needles.forEach((n, i) => {
        const affected = audience === "everyone" || (audience === "me") === (i === player);
        if (n.alive && affected) n.effects.push({ notion, remaining: duration });
      });
      return;
    }
    if (notion === "lampOut") this.lampOut = duration;
    else if (notion === "buttonJar") for (let i = 0; i < 4; i++) this.dropButton();
    else if (notion === "seamRipper") this.removeThreads(() => true);
    else if (notion === "moths") {
      const holes = Array.from({ length: 6 }, () => ({ ...this.randomPosition(80), r: this.random.between(70, 130) }));
      this.removeThreads((s) => holes.some((h) => Math.hypot((s.ax + s.bx) / 2 - h.x, (s.ay + s.by) / 2 - h.y) < h.r));
    }
  }

  private removeThreads(eaten: (s: Segment) => boolean): void {
    this.needles.forEach((_, i) => this.closeThread(i));
    const all = [...this.segments.values()];
    const ids = all.filter(eaten).map((s) => s.id);
    const everything = ids.length === all.length;
    for (const id of ids) this.segments.delete(id);
    for (const cell of this.grid) cell.length = 0;
    for (const s of this.segments.values()) this.addToGrid(s);
    this.events.push(everything ? { e: "ripped", before: this.nextId } : { e: "ripped", before: this.nextId, ids });
  }

  // Helpers

  private store(s: Segment): void {
    this.segments.set(s.id, s);
    this.addToGrid(s);
  }

  private addToGrid(s: Segment): void {
    const x0 = Math.max(0, Math.floor((Math.min(s.ax, s.bx) - s.radius) / CELL));
    const x1 = Math.min(COLUMNS - 1, Math.floor((Math.max(s.ax, s.bx) + s.radius) / CELL));
    const y0 = Math.max(0, Math.floor((Math.min(s.ay, s.by) - s.radius) / CELL));
    const y1 = Math.min(ROWS - 1, Math.floor((Math.max(s.ay, s.by) + s.radius) / CELL));
    for (let row = y0; row <= y1; row++) for (let c = x0; c <= x1; c++) this.grid[row * COLUMNS + c]!.push(s);
  }

  private randomPosition(margin: number): { x: number; y: number } {
    return { x: this.random.between(margin, CLOTH.width - margin), y: this.random.between(margin, CLOTH.height - margin) };
  }

  private makeNeedle(): Needle {
    let p = this.randomPosition(170);
    for (let i = 0; i < 60 && this.needles.some((n) => Math.hypot(n.x - p.x, n.y - p.y) < 260); i++) p = this.randomPosition(170);
    const angle = Math.atan2(CLOTH.height / 2 - p.y, CLOTH.width / 2 - p.x) + this.random.between(-1.1, 1.1);
    return {
      ...p, angle, alive: true, effects: [], travelled: 0, skips: false,
      untilToggle: this.random.between(170, 430), input: 0, previousInput: 0,
    };
  }
}
