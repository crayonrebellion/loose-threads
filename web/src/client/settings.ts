import { DEFAULT_OPTIONS, LEVELS, TARGETS, type Options } from "../room/protocol";
import { TRACKS, type Track } from "./sound";

export interface Key { code: string; label: string }
export type KeyPair = [Key, Key];

export interface Settings {
  name: string;
  /** `null` means that the music is off. */
  track: Track | null;
  sound: boolean;
  /** The keys of the first, second, and later player on this keyboard. */
  keys: KeyPair[];
  /** The options of the last room that this player made. */
  options: Options;
}

const pair = (a: string, aLabel: string, b: string, bLabel: string): KeyPair => [{ code: a, label: aLabel }, { code: b, label: bLabel }];
const DEFAULTS: Settings = {
  name: "", track: "treadle", sound: true, options: DEFAULT_OPTIONS,
  keys: [
    pair("ArrowLeft", "←", "ArrowRight", "→"), pair("KeyA", "A", "KeyS", "S"), pair("KeyK", "K", "KeyL", "L"),
    pair("KeyV", "V", "KeyB", "B"), pair("Digit1", "1", "KeyQ", "Q"), pair("Digit9", "9", "Digit0", "0"),
  ],
};

export function loadSettings(): Settings {
  let saved: Partial<Settings> = {};
  try { saved = JSON.parse(localStorage.getItem("settings") ?? "{}") as Partial<Settings>; } catch { /* The browser blocks the storage, or the data is damaged. */ }
  const s = { ...DEFAULTS, ...saved };
  if (!Array.isArray(s.keys) || s.keys.length !== 6) s.keys = DEFAULTS.keys;
  if (s.track !== null && !TRACKS.some((t) => t.id === s.track)) s.track = DEFAULTS.track;
  if (!TARGETS.includes(s.options?.target as never) || !LEVELS.includes(s.options?.level as never)) s.options = DEFAULT_OPTIONS;
  return s;
}

export function saveSettings(s: Settings): void {
  try { localStorage.setItem("settings", JSON.stringify(s)); } catch { /* The game also works without the storage. */ }
}
