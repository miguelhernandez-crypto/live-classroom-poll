"use client";

export default function QuizError({ reset }: { reset: () => void }) {
  return <section className="host-empty"><h1 className="host-title">Your quiz space is unavailable.</h1><p>Please check your connection and try again.</p><button type="button" className="button" onClick={reset}>Try again</button></section>;
}
