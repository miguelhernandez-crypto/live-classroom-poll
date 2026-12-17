import type { Metadata } from "next";
import { requireHost } from "@/lib/supabase/require-host";
import Link from "next/link";
import { listQuizzes } from "@/lib/classroom/queries";

export const metadata: Metadata = { title: "My quizzes" };
export default async function QuizzesPage() {
  const host = await requireHost();
  const quizzes = await listQuizzes();
  return <><p className="eyebrow">YOUR CLASSROOM</p><div className="library-heading"><div><h1 className="host-title">My quizzes</h1><p className="host-intro">Signed in as {host.email}</p></div><Link className="button" href="/host/quizzes/new">Create a quiz</Link></div>
    {quizzes.length ? <div className="quiz-library">{quizzes.map((quiz) => <article className="quiz-library-card" key={quiz.id}><span className="question-badge">{quiz.locked_at ? "Hosted · content locked" : "Editable draft"}</span><h2>{quiz.title}</h2><p>Saved version {quiz.version}</p><Link className="text-link" href={`/host/quizzes/${quiz.id}`}>{quiz.locked_at ? "View quiz" : "Edit quiz"}</Link></article>)}</div>
      : <section className="host-empty"><span className="entry-icon" aria-hidden="true">▥</span><h2>Your next great question starts here.</h2><p>Create your first quiz and build a conversation for your class.</p><Link className="text-link" href="/host/quizzes/new">Create your first quiz</Link></section>}
  </>;
}
