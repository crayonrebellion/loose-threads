import { info, type EffectKind, type Notion } from "./notions";

/** The simulation runs at a fixed rate on the server and in the browser. */
export const TICK_RATE = 60;
export const TICK = 1 / TICK_RATE;

export const CLOTH = { width: 1600, height: 1000 };
const SPEED = 132;
const TURN_RATE = 2.75;
const RADIUS = 4;

export type Turn = -1 | 0 | 1;

export interface Segment {
  id: number;
  ax: number;
  ay: number;
  bx: number;
  by: number;
  radius: number;
  owner: number;
  /** The distance that the owner had travelled at each end. */
  from: number;
  to: number;
}

export interface Effect {
  notion: Notion;
  remaining: number;
}

export interface Needle {
  x: number;
  y: number;
  angle: number;
  alive: boolean;
  effects: Effect[];
  travelled: number;
  /** True while the needle skips a stitch and leaves no thread. */
  skips: boolean;
  untilToggle: number;
  /** -1 steers left, 0 goes straight, and 1 steers right. */
  input: Turn;
  previousInput: Turn;
}

export function count(n: Needle, kind: EffectKind): number {
  let total = 0;
  for (const e of n.effects) if (info(e.notion).effect === kind) total++;
  return total;
}

export function has(n: Needle, kind: EffectKind): boolean {
  return count(n, kind) > 0;
}

const clamp = (x: number, low: number, high: number) => Math.min(Math.max(x, low), high);

export function speedOf(n: Needle): number {
  return SPEED * clamp(1.55 ** count(n, "fast") * 0.6 ** count(n, "slow"), 0.36, 2.4);
}

export function radiusOf(n: Needle): number {
  return RADIUS * clamp(2 ** count(n, "thick") * 0.5 ** count(n, "thin"), 0.4, 4);
}

/** Fast needles turn at a higher rate, so that their curves stay useful. */
export function turnRateOf(n: Needle): number {
  return TURN_RATE * (speedOf(n) / SPEED) ** 0.7;
}

export function sews(n: Needle): boolean {
  return !n.skips && !has(n, "thimble");
}

/**
 * Moves a needle by one tick. The server uses this function for the true position.
 * The browser uses it to predict the position, so that the controls have no delay.
 */
export function advance(n: Needle, nextStitch: () => number): void {
  if (n.effects.length > 0) {
    for (const e of n.effects) e.remaining -= TICK;
    n.effects = n.effects.filter((e) => e.remaining > 0);
  }
  const turn = has(n, "flipped") ? -n.input : n.input;
  if (has(n, "zigzag")) {
    if (n.input !== 0 && n.input !== n.previousInput) n.angle += (turn * Math.PI) / 2;
  } else {
    n.angle += turn * turnRateOf(n) * TICK;
  }
  n.previousInput = n.input;

  const distance = speedOf(n) * TICK;
  n.x += Math.cos(n.angle) * distance;
  n.y += Math.sin(n.angle) * distance;
  n.travelled += distance;
  n.untilToggle -= distance;
  if (n.untilToggle <= 0) {
    n.skips = !n.skips;
    n.untilToggle = n.skips ? radiusOf(n) * 4 + 24 : nextStitch();
  }
}

/** Moves a needle to the opposite side if it can cross the hem. Returns true if it crossed. */
export function crossHem(n: Needle): boolean {
  if (!has(n, "wrap")) return false;
  const { x, y } = n;
  if (n.x < 0) n.x += CLOTH.width;
  else if (n.x > CLOTH.width) n.x -= CLOTH.width;
  if (n.y < 0) n.y += CLOTH.height;
  else if (n.y > CLOTH.height) n.y -= CLOTH.height;
  return n.x !== x || n.y !== y;
}
