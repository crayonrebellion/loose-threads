import { describe, expect, it } from "vitest";
import { Bot, type Level } from "../src/rules/bot";
import { winnerOf } from "../src/rules/match";
import { CLOTH, type Needle } from "../src/rules/needle";
import { ALL_NOTIONS } from "../src/rules/notions";
import { Round } from "../src/rules/round";

/** Makes a plain round with needles at fixed positions and without random gaps. */
function placed(...needles: Partial<Needle>[]): Round {
  const round = new Round(needles.length, false, 1);
  needles.forEach((n, i) => Object.assign(round.needles[i]!, { untilToggle: 1e6, angle: 0 }, n));
  return round;
}

function play(levels: Level[], seed: number, fancy = true): Round {
  const round = new Round(levels.length, fancy, seed);
  const bots = levels.map((l, i) => new Bot(l, seed * 7 + i));
  for (let t = 0; t < 60 * 240 && !round.finished; t++) {
    round.needles.forEach((n, i) => { if (n.alive) round.setInput(i, bots[i]!.decide(i, round)); });
    round.step();
  }
  return round;
}

const run = (round: Round, ticks: number) => { for (let i = 0; i < ticks; i++) round.step(); };

describe("round", () => {
  it("snaps a needle at the hem and gives a point to the other needle", () => {
    const round = placed({ x: CLOTH.width - 30, y: 500 }, { x: 200, y: 200 });
    run(round, 60);
    expect(round.needles[0]!.alive).toBe(false);
    expect(round.finished).toBe(true);
    const events = round.takeEvents();
    expect(events.filter((e) => e.e === "scored")).toEqual([{ e: "scored", p: 1 }]);
    expect(events.at(-1)).toEqual({ e: "finished", survivor: 1 });
  });

  it("snaps a needle at the thread of a rival, but not in a gap", () => {
    const cross = (skips: boolean) => {
      const round = placed({ x: 400, y: 500, skips }, { x: 520, y: 640, angle: -Math.PI / 2 });
      run(round, 80);
      return round.needles[1]!.alive;
    };
    expect(cross(false)).toBe(false);
    expect(cross(true)).toBe(true);
  });

  it("snaps a needle at its own thread after a full circle", () => {
    const round = placed({ x: 800, y: 500 }, { x: 200, y: 200 });
    round.setInput(0, 1);
    run(round, 60);
    expect(round.needles[0]!.alive).toBe(true);
    run(round, 120);
    expect(round.needles[0]!.alive).toBe(false);
  });

  it("leaves gaps in the thread", () => {
    const round = placed({ x: 100, y: 500, untilToggle: 300 }, { x: 100, y: 200 });
    let gap = 0;
    for (let i = 0; i < 300; i++) {
      round.step();
      if (round.needles[0]!.skips) gap++;
    }
    // The needle moves 2.2 units in a tick, and the first gap has 40 units.
    expect(gap).toBeGreaterThanOrEqual(17);
    expect(gap).toBeLessThan(80);
  });

  it("moves a needle with Open Hem to the opposite side", () => {
    const round = placed({ x: CLOTH.width - 10, y: 500 }, { x: 800, y: 200 });
    round.apply("openHem", 0);
    run(round, 30);
    expect(round.needles[0]!.alive).toBe(true);
    expect(round.needles[0]!.x).toBeLessThan(100);
  });

  it("applies each button to the correct needles", () => {
    const round = placed({ x: 400, y: 300 }, { x: 400, y: 500 }, { x: 400, y: 700 });
    round.apply("quickstitch", 0);
    round.apply("yarn", 0);
    round.apply("noHems", 0);
    expect(round.needles.map((n) => n.effects.map((e) => e.notion))).toEqual([
      ["quickstitch", "noHems"], ["yarn", "noHems"], ["yarn", "noHems"],
    ]);
  });

  it("turns one corner for each key press with Zigzag", () => {
    const round = placed({ x: 400, y: 300 }, { x: 400, y: 700 });
    round.apply("zigzag", 0);
    round.setInput(0, 1);
    run(round, 10);
    expect(round.needles[0]!.angle).toBeCloseTo(Math.PI / 2);
  });

  it("removes all threads with Seam Ripper", () => {
    const round = placed({ x: 300, y: 300 }, { x: 300, y: 700 });
    run(round, 60);
    expect(round.segments.size).toBeGreaterThan(0);
    round.apply("seamRipper", 0);
    expect(round.segments.size).toBe(0);
  });

  it("accepts every button", () => {
    for (const notion of ALL_NOTIONS) {
      const round = placed({ x: 400, y: 300 }, { x: 400, y: 700 });
      run(round, 20);
      round.apply(notion, 0);
      run(round, 20);
      expect(round.needles.every((n) => Number.isFinite(n.x + n.y + n.angle))).toBe(true);
    }
  });
});

describe("bots", () => {
  // A busy computer can need more than the standard 5 seconds.
  it("complete each round", { timeout: 30_000 }, () => {
    for (let seed = 1; seed <= 12; seed++) expect(play(["easy", "medium", "hard", "medium"], seed).finished).toBe(true);
  });

  it.each([["medium", "easy", 0.55], ["hard", "medium", 0.65]] as const)("%s beats %s", { timeout: 30_000 }, (a, b, share) => {
    let wins = 0;
    for (let seed = 1; seed <= 60; seed++) if (play([a, b], seed, false).needles[0]!.alive) wins++;
    expect(wins / 60).toBeGreaterThan(share);
  });
});

describe("match", () => {
  it("needs the target and a lead of two points", () => {
    expect(winnerOf([9, 0], 10)).toBe(null);
    expect(winnerOf([10, 9], 10)).toBe(null);
    expect(winnerOf([11, 9, 3], 10)).toBe(0);
    expect(winnerOf([4, 12, 3, 10, 0, 1], 10)).toBe(1);
  });
});
