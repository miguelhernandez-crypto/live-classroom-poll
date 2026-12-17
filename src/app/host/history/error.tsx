"use client";
export default function HistoryError({ reset }: { reset: () => void }) {
  return <section className="host-empty"><h1 className="host-title">Unable to load session history</h1><p>Check your connection and try again. Your saved results are kept.</p><button className="button" onClick={reset}>Try again</button></section>;
}
