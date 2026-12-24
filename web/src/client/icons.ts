import type { Notion } from "../rules/notions";

/** Original line icons on a grid of 24 x 24. */
const PATHS = {
  fast: "M5 6l6 6-6 6M13 6l6 6-6 6",
  slow: "M3 15h14a4 4 0 0 0 4-4M5 15a6 6 0 0 1 12 0M7 15v3M15 15v3M21 11h.01",
  thin: "M12 2v6M9 6l3 3 3-3M12 22v-6M9 18l3-3 3 3M4 12h16",
  thick: "M12 9V3M9 5l3-3 3 3M12 15v6M9 19l3 3 3-3M4 12h16",
  thimble: "M7 20l1.6-12a3.4 3.4 0 0 1 6.8 0L17 20zM6 20h12M10 10h.01M14 10h.01M12 13h.01M9.6 16h.01M14.4 16h.01",
  corner: "M4 19h8V7h8M16.5 3.5L20 7l-3.500 3.500",
  across: "M3 12h18M7 8l-4 4 4 4M17 8l4 4-4 4",
  allWays: "M12 3v18M3 12h18M9 6l3-3 3 3M9 18l3 3 3-3M6 9l-3 3 3 3M18 9l3 3-3 3",
  swap: "M4 9h14M14 5l4 4-4 4M20 16H6M10 12l-4 4 4 4",
  scissors: "M6 9a3 3 0 1 0 0-6 3 3 0 0 0 0 6zM6 21a3 3 0 1 0 0-6 3 3 0 0 0 0 6zM8.200 8.200L20 19M8.200 15.800L20 5",
  plus: "M12 4v16M4 12h16",
  moth: "M12 7v12M12 9C9 3 3 4 3 8s4 6 9 4M12 9c3-6 9-5 9-1s-4 6-9 4M12 13c-4 0-6 2-5 5s4 2 5-1M12 13c4 0 6 2 5 5s-4 2-5-1M12 7l-2-3M12 7l2-3",
  lamp: "M9 18h6M10 21h4M8.500 15A6 6 0 1 1 15.500 15v1h-7zM4 3l16 18",
};

const ICONS: Record<Notion, keyof typeof PATHS> = {
  quickstitch: "fast", hurry: "fast", basting: "slow", drag: "slow", silk: "thin", yarn: "thick", thimble: "thimble",
  zigzag: "corner", crossStitch: "corner", openHem: "across", noHems: "allWays", insideOut: "swap", seamRipper: "scissors",
  buttonJar: "plus", moths: "moth", lampOut: "lamp",
};

export const iconPath = (notion: Notion) => PATHS[ICONS[notion]];
