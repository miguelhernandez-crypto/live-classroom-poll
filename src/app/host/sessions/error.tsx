"use client";

export default function SessionError({ reset }: { reset: () => void }) {
  return <section className="host-empty"><h1 className="host-title">Your session is unavailable.</h1><p>Check your connection and try again.</p><button className="button" onClick={reset}>Try again</button></section>;
}
