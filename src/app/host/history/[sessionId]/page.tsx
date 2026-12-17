import type { Metadata } from "next";
import Link from "next/link";
import { notFound, redirect } from "next/navigation";
import { loadSessionHistory } from "@/lib/classroom/history";
import { formatHistoryDate } from "@/lib/classroom/history-data";
import { isUuid } from "@/lib/validation/classroom";
import { Leaderboard } from "@/components/classroom/leaderboard";
import { HostAnswerChart } from "@/components/classroom/host-answer-chart";

export const metadata: Metadata = { title: "Saved session results" };
export default async function HistoryDetail({ params }: { params: Promise<{ sessionId: string }> }) {
  const { sessionId } = await params;
  if (!isUuid(sessionId)) notFound();
  const result = await loadSessionHistory(sessionId);
  if (!result) notFound();
  if (result.ongoing) redirect(`/host/sessions/${sessionId}`);
  const { session, quiz, participants, responseCount, leaderboard, summaries } = result;
  return <><Link className="text-link" href="/host/history">Back to session history</Link>
    <p className="eyebrow">SAVED RESULTS</p><h1 className="host-title">{quiz.title}</h1>
    <p className="host-intro">Code {session.join_code} · Ended <time dateTime={session.ended_at!}>{formatHistoryDate(session.ended_at!)}</time></p>
    <p className="history-summary">{participants.length} students · {responseCount} answers · {summaries.filter((summary) => summary.presented).length} questions presented</p>
    <Link className="text-link" href={`/host/quizzes/${quiz.library_id}`}>Edit or host this quiz again</Link>
    {session.timed ? <Leaderboard entries={leaderboard} /> : <p className="availability-notice">Scores were not enabled for this older session.</p>}
    <section className="history-questions" aria-labelledby="saved-answers-heading"><h2 id="saved-answers-heading">Answers by question</h2>
      {summaries.length === 0 && <p>This session has no questions.</p>}
      {summaries.map((summary) => <details className="history-question" key={summary.question.id}>
        <summary><span>Question {summary.question.position + 1}: {summary.question.prompt}</span><small>{summary.presented ? "View answers" : "Not presented"}</small></summary>
        {summary.presented ? <div className="history-question-content">
          <p>{summary.correctChoice ? <>Correct answer: <strong>{summary.correctChoice.label}</strong></> : "No correct answer was set for this older question."}</p>
          <HostAnswerChart answers={summary.counts} live={false} saved />
          {summary.students.length ? <div className="history-table-scroll"><table className="history-answer-table"><caption>Individual answers for question {summary.question.position + 1}</caption>
            <thead><tr><th scope="col">Student</th><th scope="col">Answer</th><th scope="col">Result</th></tr></thead>
            <tbody>{summary.students.map((student) => <tr key={student.participant.id}><th scope="row">{student.participant.nickname}</th><td>{student.choice?.label ?? "No answer submitted"}</td><td>{student.result}</td></tr>)}</tbody>
          </table></div> : <p>No students joined this session.</p>}
        </div> : <p className="history-question-content">This question was not presented before the host ended the session.</p>}
      </details>)}
    </section>
  </>;
}
