/** Use server remaining time with monotonic elapsed time, never the device wall clock. */
export function remainingRoundSeconds(deadline: string | null, serverNow: string, elapsedMs: number) {
  if (!deadline) return null;
  const remaining = Date.parse(deadline) - Date.parse(serverNow) - Math.max(0, elapsedMs);
  return Number.isFinite(remaining) ? Math.max(0, Math.ceil(remaining / 1000)) : 0;
}
