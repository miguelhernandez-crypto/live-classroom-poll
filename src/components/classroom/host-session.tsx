"use client";

import Link from "next/link";
import { useRouter } from "next/navigation";
import { createClient } from "@/lib/supabase/client";
import { useRoundClock } from "./use-round-clock";
import { useActionState, useCallback, useEffect, useState } from "react";
import { createSession, copyQuiz, controlSession } from "@/actions/classroom/sessions";
import type { ClassroomSession, Database } from "@/types/database";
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
    {disabled && !activeSessionId && <p className="field-help">Finish each question with at least two choices and one correct answer, then save your latest changes to host.</p>}
    {createState.message && <p className="save-error" role="alert">{createState.message}</p>}
    {copyState.message && <p className="save-error" role="alert">{copyState.message}</p>}
  </section>;
}

export function HostSessionControls({ session, isLastQuestion }: { session: ClassroomSession; isLastQuestion: boolean }) {
  const [state, action, pending] = useActionState<SessionActionState, FormData>(controlSession, { message: "" });
  const router = useRouter();
  const [round, setRound] = useState<Database["public"]["Functions"]["classroom_host_round"]["Returns"]>(null);
  const [roundError, setRoundError] = useState("");
  const loadRound = useCallback(async () => {
    const result = await createClient().rpc("classroom_host_round", { target_session: session.id });
    if (result.error || !result.data) { setRoundError("Unable to verify the round timer. Reconnect to try again."); return; }
    if (result.data.session.revision !== session.revision) { router.refresh(); return; }
    setRound(result.data); setRoundError("");
  }, [session.id, session.revision, router]);
  useEffect(() => {
    let active = true;
    void createClient().rpc("classroom_host_round", { target_session: session.id }).then((result) => {
      if (!active) return;
      if (result.error || !result.data) setRoundError("Unable to load the round timer. Reconnect to try again.");
      else setRound(result.data);
    });
    function resume() { if (document.visibilityState === "visible") void loadRound(); }
    window.addEventListener("online", resume);
    document.addEventListener("visibilitychange", resume);
    return () => { active = false; window.removeEventListener("online", resume); document.removeEventListener("visibilitychange", resume); };
  }, [session.id, loadRound]);
  const expire = useCallback(() => { void loadRound(); }, [loadRound]);
  const remaining = useRoundClock(round?.round_closed ? null : round?.session.question_deadline ?? null, round?.server_now ?? null, expire);
  const waiting = session.timed && session.status === "live" && !round?.round_closed;
  if (session.status === "ended") return <p className="save-success" role="status">Session ended. Your questions and responses remain saved.</p>;
  const intent = session.status === "lobby" ? "start" : "next";
  return <section className="session-controls" aria-label="Host session controls">
    {session.timed && session.status === "live" && <div className="host-round-status" role="status">
      <p className="round-timer">{round?.round_closed ? "Time’s up — answers revealed" : `${remaining ?? 30} seconds remaining`}</p>
      {round?.round_closed && <p>Correct answer: <strong>{round.correct_label}</strong></p>}
      {waiting && <p>Next question unlocks when the round ends.</p>}
    </div>}
    {roundError && <p role="alert">{roundError} <button type="button" className="text-link" onClick={() => { void loadRound(); }}>Reconnect</button></p>}
    {!(session.status === "live" && isLastQuestion) && <form action={action}>
      <input type="hidden" name="sessionId" value={session.id} /><input type="hidden" name="revision" value={session.revision} /><input type="hidden" name="intent" value={intent} />
      <button className="button" disabled={pending || waiting || !!roundError}>{pending ? "Updating…" : intent === "start" ? "Start first question" : "Next question"}</button>
    </form>}
    {session.status === "live" && isLastQuestion && <p className="field-help">This is the final question. End the session after this round finishes.</p>}
    <form action={action} className="end-session-form">
      <input type="hidden" name="sessionId" value={session.id} /><input type="hidden" name="revision" value={session.revision} /><input type="hidden" name="intent" value="end" />
      <label><input type="checkbox" name="confirmEnd" value="yes" required disabled={pending} /> Confirm ending this session</label>
      <button className="button button-secondary" disabled={pending || waiting || !!roundError}>End session</button>
    </form>
    {state.message && <p className={state.conflict ? "save-error" : "field-help"} role="status">{state.message}</p>}
  </section>;
}
