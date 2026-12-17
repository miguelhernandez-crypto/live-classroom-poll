/** Available podium places always appear from third to first; handles small classes. */
export function podiumOrder<T extends { rank: number }>(entries: T[]): T[] {
  return entries.filter((entry) => entry.rank >= 1 && entry.rank <= 3).sort((a, b) => b.rank - a.rank);
}
export function podiumRevealCount(places: number, elapsedMs: number) {
  return Math.min(places, Math.max(1, Math.floor(Math.max(0, elapsedMs) / 2000) + 1));
}
