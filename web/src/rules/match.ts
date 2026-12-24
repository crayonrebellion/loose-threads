/** A match needs the target score and a lead of two points. */
export const LEAD = 2;

/** Returns the index of the winner, or null if nobody has won yet. */
export function winnerOf(scores: number[], target: number): number | null {
  const order = scores.map((score, i) => ({ score, i })).sort((a, b) => b.score - a.score);
  const [first, second] = order;
  if (!first || first.score < target) return null;
  return second && first.score - second.score < LEAD ? null : first.i;
}
