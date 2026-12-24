import { has, CLOTH, radiusOf, speedOf, TICK, turnRateOf, type Needle, type Turn } from "./needle";
import { Random } from "./random";
import type { Round } from "./round";

export type Level = "easy" | "medium" | "hard";

/** The limits that make a level weaker or stronger. */
interface Skill {
  /** The number of ticks between two decisions. */
  interval: number;
  /** The distance that the bot sees ahead. */
  reach: number;
  /** The size of the random error when the bot compares two curves. */
  error: number;
  /** The probability that the bot loses attention at a decision, and the time in ticks. */
  lapse: number;
  lapseTicks: [number, number];
  /** The probability that reversed controls confuse the bot. */
  confusion: number;
  /** True when the bot predicts the path of its rivals. */
  predicts: boolean;
}

// The Mac version runs at 120 ticks each second, so its tick counts are two times as large.
const SKILLS: Record<Level, Skill> = {
  easy: { interval: 13, reach: 120, error: 60, lapse: 0.09, lapseTicks: [20, 42], confusion: 0.45, predicts: false },
  medium: { interval: 8, reach: 190, error: 34, lapse: 0.03, lapseTicks: [15, 30], confusion: 0.28, predicts: false },
  hard: { interval: 3, reach: 330, error: 14, lapse: 0, lapseTicks: [0, 0], confusion: 0.12, predicts: true },
};

interface Plan { turn: Turn; seconds: number }
const CURVES: Plan[] = [
  { turn: 0, seconds: 0 },
  { turn: -1, seconds: 0.18 }, { turn: 1, seconds: 0.18 },
  { turn: -1, seconds: 0.5 }, { turn: 1, seconds: 0.5 },
  { turn: -1, seconds: 9 }, { turn: 1, seconds: 9 },
];
const CORNERS: Plan[] = [{ turn: 0, seconds: 0 }, { turn: -1, seconds: 0 }, { turn: 1, seconds: 0 }];

/** A computer player. It compares a few possible curves and follows the safest one. */
export class Bot {
  private readonly skill: Skill;
  private readonly random: Random;
  private ticks: number;
  private output: Turn = 0;
  /** The ticks that remain before the bot releases the key. */
  private hold = 0;
  /** The ticks that remain while the bot does not pay attention. */
  private absent = 0;

  constructor(level: Level, seed = Random.seed()) {
    this.skill = SKILLS[level];
    this.random = new Random(seed);
    this.ticks = seed % this.skill.interval;
  }

  decide(player: number, round: Round): Turn {
    const { skill, random } = this;
    this.ticks++;
    if (this.hold > 0 && --this.hold === 0) this.output = 0;
    if (this.absent > 0) { this.absent--; return this.output; }
    if (this.ticks % skill.interval !== 0) return this.output;
    if (random.next() < skill.lapse) {
      this.absent = random.integer(...skill.lapseTicks);
      return this.output;
    }
    const n = round.needles[player]!;
    const zigzag = has(n, "zigzag");
    // The needle turns a corner on each key press, so the bot must release the key first.
    if (zigzag && this.output !== 0) return (this.output = 0);

    let goal: { x: number; y: number } | null = null;
    let nearest = 420;
    for (const b of round.buttons) {
      const d = Math.hypot(b.x - n.x, b.y - n.y);
      if (d < nearest) { nearest = d; goal = b; }
    }

    let best: Plan = CURVES[0]!;
    let bestScore = -Infinity;
    for (const plan of zigzag ? CORNERS : CURVES) {
      let score = this.rate(plan, n, player, round, zigzag, goal) + random.between(0, skill.error);
      if (plan.turn === this.output) score += 6;
      if (score > bestScore) { bestScore = score; best = plan; }
    }
    // Reversed controls confuse a bot some of the time, as they confuse a person.
    const reverses = has(n, "flipped") && random.next() > skill.confusion;
    this.output = (reverses ? -best.turn : best.turn) as Turn;
    this.hold = zigzag || best.turn === 0 ? 0 : Math.max(1, Math.floor(best.seconds / TICK));
    return this.output;
  }

  private rate(plan: Plan, n: Needle, player: number, round: Round, zigzag: boolean, goal: { x: number; y: number } | null): number {
    const stride = 6;
    const dt = stride / speedOf(n), turnRate = turnRateOf(n), r = radiusOf(n), wraps = has(n, "wrap");
    let { x, y, angle } = n;
    if (zigzag) angle += (plan.turn * Math.PI) / 2;
    let travelled = 0, time = 0, tight = 0, nearestGoal = Infinity;
    while (travelled < this.skill.reach) {
      if (!zigzag && time < plan.seconds) angle += plan.turn * turnRate * dt;
      x += Math.cos(angle) * stride;
      y += Math.sin(angle) * stride;
      if (wraps) {
        x = (x + CLOTH.width) % CLOTH.width;
        y = (y + CLOTH.height) % CLOTH.height;
      }
      travelled += stride;
      time += dt;
      if (round.isBlocked(x, y, r, player, n.travelled + travelled)) break;
      if (round.isBlocked(x, y, r + 9, player, n.travelled + travelled)) tight++;
      if (this.skill.predicts) {
        round.needles.forEach((rival, i) => {
          if (i === player || !rival.alive) return;
          const ahead = Math.min(travelled, 120);
          if (Math.hypot(rival.x + Math.cos(rival.angle) * ahead - x, rival.y + Math.sin(rival.angle) * ahead - y) < 26) tight += 3;
        });
      }
      if (goal) nearestGoal = Math.min(nearestGoal, Math.hypot(goal.x - x, goal.y - y));
    }
    let score = travelled - tight * 5;
    if (goal && travelled >= this.skill.reach) score += Math.max(0, 120 - nearestGoal * 0.4);
    return score;
  }
}
