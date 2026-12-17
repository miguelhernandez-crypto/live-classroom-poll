import type { Metadata } from "next";
import Link from "next/link";
import { listSessionHistory } from "@/lib/classroom/history";
import { formatHistoryDate, parseHistoryPage } from "@/lib/classroom/history-data";

export const metadata: Metadata = { title: "Session history" };
export default async function HistoryPage({ searchParams }: { searchParams: Promise<{ page?: string }> }) {
  const page = parseHistoryPage((await searchParams).page);
  const { sessions, hasMore } = await listSessionHistory(page);
  return <><p className="eyebrow">YOUR PAST CLASSES</p><h1 className="host-title">Session history</h1>
    <p className="host-intro">Revisit completed games, final scores and your students’ answers.</p>
    {sessions.length ? <div className="history-list">{sessions.map((session) => <article key={session.id} className="history-card">
      <div><span className="question-badge">Completed</span><h2>{session.quiz.title}</h2>
        <p>Code <strong>{session.join_code}</strong> · {session.timed ? session.scoring_mode === "speed" ? "Speed scoring" : "1,000-point answers" : "Unscored session"}</p>
        <p>Ended <time dateTime={session.ended_at!}>{formatHistoryDate(session.ended_at!)}</time></p>
      </div><Link className="button button-secondary" href={`/host/history/${session.id}`}>View results</Link>
    </article>)}</div> : <section className="host-empty"><h2>{page > 1 ? "No more sessions" : "No completed games yet"}</h2><p>Finish a session to see its saved results here.</p><Link className="text-link" href="/host/quizzes">Go to my quizzes</Link></section>}
    {(page > 1 || hasMore) && <nav className="history-pagination" aria-label="History pages">
      {page > 1 && <Link className="button button-secondary" href={`/host/history?page=${page - 1}`}>Newer sessions</Link>}
      {hasMore && <Link className="button button-secondary" href={`/host/history?page=${page + 1}`}>Older sessions</Link>}
    </nav>}
  </>;
}
