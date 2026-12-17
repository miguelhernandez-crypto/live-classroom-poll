import type { Metadata } from "next";
import Link from "next/link";
import { notFound } from "next/navigation";
import { loadHostSession } from "@/lib/classroom/queries";
import { isUuid } from "@/lib/validation/classroom";
import { HostSessionControls } from "@/components/classroom/host-session";
import { SessionJoinQr } from "@/components/classroom/session-join-qr";

export const metadata: Metadata = { title: "Host session" };
export default async function HostSessionPage({ params }: { params: Promise<{ sessionId: string }> }) {
  const { sessionId } = await params;
  if (!isUuid(sessionId)) notFound();
  const result = await loadHostSession(sessionId);
  if (!result) notFound();
  const { session, quiz, questions, choices } = result;
  const index = questions.findIndex((question) => question.id === session.current_question_id);
  const current = questions[index];
  return <><Link className="text-link" href={`/host/quizzes/${quiz.library_id}`}>Back to quiz</Link><p className="eyebrow">{session.status === "lobby" ? "CLASSROOM LOBBY" : session.status === "live" ? "HOST SPACE" : "SAVED SESSION"}</p><h1 className="host-title">{quiz.title}</h1>
    <div className="host-session-grid"><section className="session-question">
      {session.status === "ended" ? <><span className="question-badge">Quiz complete</span><h2>Let’s reveal the winners.</h2></> : session.status === "lobby" ? <><span className="question-badge">Ready to begin</span><h2>Your classroom starts here.</h2><p>Start the first question when you’re ready.</p><p className="field-help">{questions.length} saved questions in this quiz.</p></>
        : current ? <><span className="question-badge">Question {index + 1} of {questions.length}</span><h2>{current.prompt}</h2><ul className="host-answer-list">{choices.filter((choice) => choice.question_id === current.id).map((choice, choiceIndex) => <li key={choice.id}><span>{String.fromCharCode(65 + choiceIndex)}</span>{choice.label}</li>)}</ul></>
          : <h2>Session ended before the first question.</h2>}
      <HostSessionControls key={`${session.id}-${session.revision}`} session={session} isLastQuestion={index === questions.length - 1} />
    </section><aside className="session-code-panel"><p className="eyebrow">JOIN CODE</p><p className="session-code">{session.join_code}</p><p>{session.status === "ended" ? "This session has ended. Its code is closed." : "Students can scan the QR code or type the join code."}</p>
      {session.status !== "ended" && <SessionJoinQr code={session.join_code} />}
      <span className="question-badge">{session.status === "lobby" ? "Lobby" : session.status === "live" ? "Question active" : "Ended"}</span>
    </aside></div>
  </>;
}
