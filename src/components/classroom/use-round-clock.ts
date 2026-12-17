"use client";
import { useEffect, useState } from "react";
import { remainingRoundSeconds } from "@/lib/classroom/round-clock";

/** Local display ticks only; one authoritative read at expiry, no network polling. */
export function useRoundClock(deadline: string | null, serverNow: string | null, onExpire: () => void) {
  const [tick, setTick] = useState<{ deadline: string | null; serverNow: string; remaining: number | null } | null>(null);
  useEffect(() => {
    if (!deadline || !serverNow) return;
    const receivedAt = performance.now();
    function update() {
      setTick({ deadline, serverNow: serverNow!, remaining: remainingRoundSeconds(deadline, serverNow!, performance.now() - receivedAt) });
    }
    const interval = window.setInterval(update, 200);
    const timeout = window.setTimeout(onExpire, Math.max(0, Date.parse(deadline) - Date.parse(serverNow)) + 100);
    return () => { window.clearInterval(interval); window.clearTimeout(timeout); };
  }, [deadline, serverNow, onExpire]);
  if (!deadline || !serverNow) return null;
  return tick?.deadline === deadline && tick.serverNow === serverNow ? tick.remaining : remainingRoundSeconds(deadline, serverNow, 0);
}
