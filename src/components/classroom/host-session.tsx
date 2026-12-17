"use client";

import Link from "next/link";
import { useActionState } from "react";
import { createSession, copyQuiz, controlSession } from "@/actions/classroom/sessions";
import type { ClassroomSession } from "@/types/database";
import type { SessionActionState } from "@/lib/validation/sessions";

export function QuizSessionActions({ quizId, version, locked, disabled, activeSessionId }: {
  quizId: string; version: number; locked: boolean; disabled: boolean; activeSessionId?: string;
}) {
  const [createState, createAction, creating] = useActionState<SessionActionState, FormData>(createSession, { message: "" });
  const [copyState, copyAction, copying] = useActionState<SessionActionState, FormData>(copyQuiz, { message: "" });
  return <section className="hosting-section" aria-labelledby="hosting-heading"><h2 id="hosting-heading">Bring your quiz to class</h2><p>{locked ? "This quiz is preserved for history. Host it again or make an editable copy." : "Hosting freezes the saved questions and choices. Save any changes before creating a session."}</p>
    <div className="hosting-actions">
      {activeSessionId ? <Link className="button" href={`/host/sessions/${activeSessionId}`}>Resume session</Link>
        : <form action={createAction}><input type="hidden" name="quizId" value={quizId} /><input type="hidden" name="version" value={version} /><button className="button" disabled={disabled || creating || copying}>{creating ? "Creating…" : "Create live session"}</button></form>}
      {locked && <form action={copyAction}><input type="hidden" name="quizId" value={quizId} /><button className="button button-secondary" disabled={copying || creating}>{copying ? "Copying…" : "Make editable copy"}</button></form>}
    </div>
    {disabled && !activeSessionId && <p className="field-help">Finish each question with at least two choices, then save your latest changes to host.</p>}
    {createState.message && <p className="save-error" role="alert">{createState.message}</p>}
    {copyState.message && <p className="save-error" role="alert">{copyState.message}</p>}
  </section>;
}

export function HostSessionControls({ session, isLastQuestion }: { session: ClassroomSession; isLastQuestion: boolean }) {
  const [state, action, pending] = useActionState<SessionActionState, FormData>(controlSession, { message: "" });
  if (session.status === "ended") return <p className="save-success" role="status">Session ended. Your questions and responses remain saved.</p>;
  const intent = session.status === "lobby" ? "start" : "next";
  return <section className="session-controls" aria-label="Host session controls">
    {!(session.status === "live" && isLastQuestion) && <form action={action}>
      <input type="hidden" name="sessionId" value={session.id} /><input type="hidden" name="revision" value={session.revision} /><input type="hidden" name="intent" value={intent} />
      <button className="button" disabled={pending}>{pending ? "Updating…" : intent === "start" ? "Start first question" : "Next question"}</button>
    </form>}
    {session.status === "live" && isLastQuestion && <p className="field-help">This is the final question. End the session when everyone is finished.</p>}
    <form action={action} className="end-session-form">
      <input type="hidden" name="sessionId" value={session.id} /><input type="hidden" name="revision" value={session.revision} /><input type="hidden" name="intent" value="end" />
      <label><input type="checkbox" name="confirmEnd" value="yes" required disabled={pending} /> Confirm ending this session</label>
      <button className="button button-secondary" disabled={pending}>End session</button>
    </form>
    {state.message && <p className={state.conflict ? "save-error" : "field-help"} role="status">{state.message}</p>}
  </section>;
}
