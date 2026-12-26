/** The sewing buttons that a needle can collect in Fancy mode. The desktop version has the same table in notion.rs. */

/** Who feels the effect of a button. */
export type Audience = "me" | "rivals" | "everyone";

/** An effect that changes one needle for a limited time. */
export type EffectKind = "fast" | "slow" | "thin" | "thick" | "thimble" | "zigzag" | "wrap" | "flipped";

export interface NotionInfo {
  title: string;
  summary: string;
  audience: Audience;
  /** Without an effect, the button changes the cloth itself. */
  effect?: EffectKind;
  /** The time in seconds. */
  duration: number;
}

export const NOTIONS = {
  quickstitch: { title: "Quickstitch", summary: "You move faster.", audience: "me", effect: "fast", duration: 4 },
  basting: { title: "Basting", summary: "You move slower.", audience: "me", effect: "slow", duration: 5 },
  silk: { title: "Silk", summary: "Your thread becomes thin.", audience: "me", effect: "thin", duration: 8 },
  thimble: { title: "Thimble", summary: "You pass over all threads.", audience: "me", effect: "thimble", duration: 3.5 },
  zigzag: { title: "Zigzag", summary: "You turn at right angles.", audience: "me", effect: "zigzag", duration: 5 },
  openHem: { title: "Open Hem", summary: "You cross the hem to the other side.", audience: "me", effect: "wrap", duration: 8 },
  hurry: { title: "Hurry", summary: "Rivals move faster.", audience: "rivals", effect: "fast", duration: 3.5 },
  drag: { title: "Drag", summary: "Rivals move slower.", audience: "rivals", effect: "slow", duration: 5 },
  yarn: { title: "Yarn", summary: "Rival threads become thick.", audience: "rivals", effect: "thick", duration: 6 },
  insideOut: { title: "Inside Out", summary: "Rival controls are reversed.", audience: "rivals", effect: "flipped", duration: 4.5 },
  crossStitch: { title: "Cross-stitch", summary: "Rivals turn at right angles.", audience: "rivals", effect: "zigzag", duration: 5 },
  seamRipper: { title: "Seam Ripper", summary: "All threads come out of the cloth.", audience: "everyone", duration: 0 },
  noHems: { title: "No Hems", summary: "Everyone can cross the hem.", audience: "everyone", effect: "wrap", duration: 8 },
  buttonJar: { title: "Button Jar", summary: "More buttons fall on the cloth.", audience: "everyone", duration: 0 },
  moths: { title: "Moths", summary: "Moths eat holes in the threads.", audience: "everyone", duration: 0 },
  lampOut: { title: "Lamp Out", summary: "Only the needles give light.", audience: "everyone", duration: 8 },
} satisfies Record<string, NotionInfo>;

export type Notion = keyof typeof NOTIONS;
export const ALL_NOTIONS = Object.keys(NOTIONS) as Notion[];

export function info(notion: Notion): NotionInfo {
  return NOTIONS[notion];
}
