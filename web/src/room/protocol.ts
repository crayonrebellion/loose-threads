import type { Level } from "../rules/bot";
import type { Needle, Segment, Turn } from "../rules/needle";
import { ALL_NOTIONS } from "../rules/notions";
import type { Button, RoundEvent } from "../rules/round";

export const SEATS = 6;
export const NAME_LIMIT = 12;
export const CODE_LENGTH = 5;
/** These letters and digits do not look like each other. */
export const CODE_LETTERS = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";
export const CODE_PATTERN = new RegExp(`^[${CODE_LETTERS}]{${CODE_LENGTH}}$`);

export const TARGETS = [10, 20, 30] as const;
export const LEVELS: readonly Level[] = ["easy", "medium", "hard"];

export interface Options {
  fancy: boolean;
  /** The points that a player needs to win. */
  target: number;
  level: Level;
}

export const DEFAULT_OPTIONS: Options = { fancy: true, target: 20, level: "medium" };

export type Phase = "lobby" | "countdown" | "playing" | "roundOver" | "matchOver";

export interface SeatState {
  /** An empty name means that the player did not write one. */
  name: string;
  bot: boolean;
  /** True while the player has no connection. A bot steers the needle during that time. */
  away: boolean;
  score: number;
}

export type ClientMessage =
  | { t: "join"; name: string; token: string }
  /** Adds one more person who uses the same browser. */
  | { t: "addPlayer"; s: number }
  | { t: "leaveSeat"; s: number }
  | { t: "move"; s: number; to: number }
  | { t: "name"; s: number; name: string }
  | { t: "bot"; s: number; on: boolean }
  | { t: "options"; options: Options }
  | { t: "start" }
  | { t: "lobby" }
  | { t: "pause"; on: boolean }
  /** An input: the seat, the tick when it starts, and the direction. */
  | { t: "i"; s: number; k: number; v: Turn }
  | { t: "ping"; c: number };

export interface RoomMessage {
  t: "room";
  phase: Phase;
  seats: (SeatState | null)[];
  options: Options;
  /** The seats that this browser steers. */
  mine: number[];
  host: boolean;
  /** The number of connected browsers. */
  people: number;
  paused: boolean;
  /** The seat that won the last round or the match. */
  winner: number | null;
}

export interface RoundMessage {
  t: "round";
  k: number;
  /** The needles start to move after this tick. */
  start: number;
  /** The seat of each needle. */
  players: number[];
  n: WireNeedle[];
  g: WireSegment[];
  b: Button[];
  l: number;
}

export interface SnapshotMessage {
  t: "s";
  k: number;
  n: WireNeedle[];
  /** The threads that became complete after the last snapshot. */
  g: WireSegment[];
  e: RoundEvent[];
  l: number;
}

export type ServerMessage =
  | RoomMessage | RoundMessage | SnapshotMessage
  | { t: "pong"; c: number; k: number }
  | { t: "bye"; reason: ByeReason };

/** `missing` means that no room has this code. `moved` means that the same player opened the room in a new window. */
export type ByeReason = "full" | "closed" | "flood" | "missing" | "moved";

// Needles and threads travel as arrays of numbers, because they are in each snapshot.

export type WireNeedle = (number | number[])[];
export type WireSegment = number[];

/** A needle in a snapshot, with the start of its open thread and the last input that the server used. */
export interface NeedleState extends Needle {
  open: { x: number; y: number; from: number; radius: number } | null;
  ack: number;
}

const round = (x: number, scale: number) => Math.round(x * scale) / scale;

export function encodeNeedle(n: Needle, open: Segment | null, ack: number): WireNeedle {
  return [
    round(n.x, 100), round(n.y, 100), round(n.angle, 10000), (n.alive ? 1 : 0) + (n.skips ? 2 : 0),
    round(n.untilToggle, 10), n.input, n.previousInput, round(n.travelled, 10), ack,
    n.effects.flatMap((e) => [ALL_NOTIONS.indexOf(e.notion), round(e.remaining, 1000)]),
    open ? [round(open.ax, 100), round(open.ay, 100), round(open.from, 10), open.radius] : [],
  ];
}

export function decodeNeedle(w: WireNeedle): NeedleState {
  const [x, y, angle, flags, untilToggle, input, previousInput, travelled, ack] = w as number[] as [
    number, number, number, number, number, Turn, Turn, number, number];
  const effects = w[9] as number[], open = w[10] as number[];
  return {
    x, y, angle, alive: (flags & 1) !== 0, skips: (flags & 2) !== 0, untilToggle, input, previousInput, travelled, ack,
    effects: Array.from({ length: effects.length / 2 }, (_, i) => ({ notion: ALL_NOTIONS[effects[i * 2]!]!, remaining: effects[i * 2 + 1]! })),
    open: open.length ? { x: open[0]!, y: open[1]!, from: open[2]!, radius: open[3]! } : null,
  };
}

export function encodeSegment(s: Segment): WireSegment {
  return [s.id, round(s.ax, 100), round(s.ay, 100), round(s.bx, 100), round(s.by, 100), s.radius, s.owner, round(s.from, 10), round(s.to, 10)];
}

export function decodeSegment(w: WireSegment): Segment {
  const [id, ax, ay, bx, by, radius, owner, from, to] = w as [number, number, number, number, number, number, number, number, number];
  return { id, ax, ay, bx, by, radius, owner, from, to };
}

/** Removes control characters and outer spaces, and limits the length. */
export function cleanName(text: unknown): string {
  if (typeof text !== "string") return "";
  const line = text.slice(0, 200).replace(/[\p{C}\p{Zl}\p{Zp}]/gu, " ").replace(/\s+/g, " ").trim();
  return [...line].slice(0, NAME_LIMIT).join("").trim();
}
