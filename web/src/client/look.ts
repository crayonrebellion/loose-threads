import type { Audience } from "../rules/notions";

export type Color = readonly [number, number, number];

/** The six needles. Each name is a traditional textile dye or cloth. */
export const DYES: readonly { name: string; rgb: Color }[] = [
  { name: "Madder", rgb: [242, 79, 69] },
  { name: "Woad", rgb: [84, 173, 250] },
  { name: "Weld", rgb: [252, 204, 56] },
  { name: "Nettle", rgb: [115, 212, 107] },
  { name: "Orchil", rgb: [219, 122, 242] },
  { name: "Linen", rgb: [242, 235, 217] },
];

export const AUDIENCE_COLORS: Record<Audience, Color> = {
  me: [158, 219, 184],
  rivals: [245, 143, 117],
  everyone: [237, 219, 179],
};

export const css = ([r, g, b]: Color, alpha = 1) => `rgb(${r} ${g} ${b} / ${alpha})`;
export const shade = (c: Color, factor: number): Color => c.map((x) => Math.min(255, Math.round(x * factor))) as unknown as Color;
