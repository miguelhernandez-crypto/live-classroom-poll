"use client";

import { useEffect, useState } from "react";
import { podiumOrder, podiumRevealCount } from "@/lib/classroom/podium";
import type { LeaderboardEntry } from "@/types/database";

type Props = { entries: LeaderboardEntry[]; ownParticipantId?: string; endedAt?: string | null; serverNow: string };

export function Leaderboard({ entries, ownParticipantId }: Pick<Props, "entries" | "ownParticipantId">) {
  return <section className="class-leaderboard" aria-label="Class leaderboard"><h2>Leaderboard</h2>
    {entries.length ? <><div className="leaderboard-scroll"><table><caption className="sr-only">Students ranked from highest to lowest score</caption>
      <thead><tr><th scope="col">Place</th><th scope="col">Student</th><th scope="col">Points</th></tr></thead>
      <tbody>{entries.map((entry) => <tr key={entry.participant_id} className={entry.participant_id === ownParticipantId ? "your-score-row" : ""}>
        <th scope="row">{entry.rank}</th><td>{entry.nickname}{entry.participant_id === ownParticipantId ? " (you)" : ""}</td><td>{entry.points.toLocaleString()}</td>
      </tr>)}</tbody></table></div><p className="field-help">Ties use total correct-answer time, then join order.</p></> : <p>No students joined this session.</p>}
  </section>;
}

export function FinalPodium({ entries, ownParticipantId, endedAt, serverNow }: Props) {
  const places = podiumOrder(entries);
  const baseElapsed = endedAt ? Math.max(0, Date.parse(serverNow) - Date.parse(endedAt)) : 0;
  const [elapsed, setElapsed] = useState<{ anchor: string; milliseconds: number } | null>(null);
  const [skip, setSkip] = useState(false);
  useEffect(() => {
    if (baseElapsed >= Math.max(0, places.length - 1) * 2000 || skip) return;
    const receivedAt = performance.now();
    const interval = window.setInterval(() => {
      const milliseconds = baseElapsed + performance.now() - receivedAt;
      setElapsed({ anchor: serverNow, milliseconds });
      if (milliseconds >= Math.max(0, places.length - 1) * 2000) window.clearInterval(interval);
    }, 150);
    return () => window.clearInterval(interval);
  }, [serverNow, baseElapsed, places.length, skip]);
  const count = skip ? places.length : podiumRevealCount(places.length, elapsed?.anchor === serverNow ? elapsed.milliseconds : baseElapsed);
  const revealed = places.slice(0, count);
  const latest = revealed.at(-1);
  return <section className="final-results" aria-label="Final quiz results"><h2>Classroom podium</h2>
    {places.length ? <>
      <p role="status" aria-live="polite">{latest ? `${latest.rank === 1 ? "First" : latest.rank === 2 ? "Second" : "Third"} place: ${latest.nickname}, ${latest.points.toLocaleString()} points` : "Revealing the winners…"}</p>
      <div className="podium-places">{[2, 1, 3].map((rank) => {
        const entry = revealed.find((item) => item.rank === rank);
        const exists = places.some((item) => item.rank === rank);
        return exists ? <div key={rank} className={`podium-place podium-place-${rank} ${entry ? "is-revealed" : ""}`}>
          <span className="podium-medal" aria-hidden="true">{rank === 1 ? "🥇" : rank === 2 ? "🥈" : "🥉"}</span>
          <strong>{entry ? entry.nickname : "Coming up…"}</strong><span>{entry ? `${entry.points.toLocaleString()} points` : ""}</span><b>{rank === 1 ? "1st" : rank === 2 ? "2nd" : "3rd"}</b>
        </div> : null;
      })}</div>
      {count < places.length && <button className="button button-secondary" onClick={() => setSkip(true)}>Show all results</button>}
      {count >= places.length && <Leaderboard entries={entries} ownParticipantId={ownParticipantId} />}
    </> : <p>No students joined this session.</p>}
  </section>;
}
