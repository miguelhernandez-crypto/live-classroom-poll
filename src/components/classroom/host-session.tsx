"use client";

import Link from "next/link";
import { useRouter } from "next/navigation";
import { createClient } from "@/lib/supabase/client";
import { createSnapshotLoader } from "@/lib/classroom/student-sync";
import { Leaderboard, FinalPodium } from "./leaderboard";
import { useRoundClock } from "./use-round-clock";
import { useActionState, useCallback, useEffect, useRef, useState } from "react";
import { createSession, copyQuiz, controlSession } from "@/actions/classroom/sessions";
import type { ClassroomSession, HostRoundSnapshot } from "@/types/database";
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
  const [round, setRound] = useState<HostRoundSnapshot | null>(null);
  const [roundError, setRoundError] = useState("");
  const refresh = useRef<(() => Promise<void>) | null>(null);
  const [liveReady, setLiveReady] = useState(false);
  const [connectionAttempt, setConnectionAttempt] = useState(0);
  useEffect(() => {
    const client = createClient();
    let active = true;
    let subscribed = false;
    const loader = createSnapshotLoader(async () => {
      const result = await client.rpc("classroom_host_round", { target_session: session.id });
      if (result.error || !result.data) throw new Error("Unable to load live results. Reconnect to try again.");
      return result.data;
    }, (value) => {
      setRound(value);
      if (value.session.revision > session.revision) router.refresh();
    }, (ready, message) => {
      if (!active) return;
      setLiveReady(ready && subscribed && navigator.onLine);
      setRoundError(message ?? "");
    });
    refresh.current = () => loader.refresh(session.revision);
    const channel = client.channel(`host-round:${session.id}:${session.revision}:${connectionAttempt}`, { config: { postgres_changes_options: { wait: true } } })
      .on("postgres_changes", { event: "UPDATE", schema: "public", table: "classroom_sessions", filter: `id=eq.${session.id}` },
        (event) => { void loader.refresh(typeof event.new.revision === "number" ? event.new.revision : session.revision); })
      .on("postgres_changes", { event: "INSERT", schema: "public", table: "classroom_responses", filter: `session_id=eq.${session.id}` },
        () => { void loader.refresh(session.revision); })
      .on("postgres_changes", { event: "INSERT", schema: "public", table: "classroom_participants", filter: `session_id=eq.${session.id}` },
        () => { void loader.refresh(session.revision); })
      .subscribe((state) => {
        if (!active) return;
        subscribed = state === "SUBSCRIBED";
        if (subscribed) void loader.refresh(session.revision);
        else { loader.invalidate(); if (state === "CHANNEL_ERROR" || state === "TIMED_OUT") setRoundError("Live results disconnected. Reconnecting…"); }
      });
    void loader.refresh(session.revision);
    function resume() {
      if (navigator.onLine && document.visibilityState === "visible") void loader.refresh(session.revision);
      else loader.invalidate();
    }
    window.addEventListener("online", resume); window.addEventListener("offline", resume);
    document.addEventListener("visibilitychange", resume);
    return () => {
      active = false; refresh.current = null; loader.dispose(); void client.removeChannel(channel);
      window.removeEventListener("online", resume); window.removeEventListener("offline", resume);
      document.removeEventListener("visibilitychange", resume);
    };
  }, [session.id, session.revision, router, connectionAttempt]);
  const expire = useCallback(() => { void refresh.current?.(); }, []);
  const remaining = useRoundClock(round?.round_closed ? null : round?.session.question_deadline ?? null, round?.server_now ?? null, expire);
  const staleControls = round?.session.revision !== session.revision;
  const waiting = session.timed && session.status === "live" && !round?.round_closed;
  if (session.status === "ended") return <><p className="save-success" role="status">Session ended. Results are saved.</p>{round ? <FinalPodium entries={round.leaderboard} endedAt={session.ended_at} serverNow={round.server_now} /> : <p role="status">Loading the podium…</p>}{roundError && <p role="alert">{roundError}</p>}</>;
  const intent = session.status === "lobby" ? "start" : "next";
  return <section className="session-controls" aria-label="Host session controls">
    {!liveReady && !roundError && <p role="status">Connecting to live results…</p>}
    {session.timed && session.status === "live" && <div className="host-round-status" role="status">
      <p className="round-timer">{round?.round_closed ? round.close_reason === "all_answered" ? "Everyone answered — round complete!" : "Time’s up — answers revealed" : `${remaining ?? 30} seconds remaining`}</p>
      {round?.round_closed && <p>Correct answer: <strong>{round.correct_label}</strong></p>}
      {waiting && <p>Next unlocks when everyone answers or the timer ends.</p>}
    </div>}
    {round && <p role="status">{session.status === "lobby" ? `${round.participant_count} students joined` : `${round.answer_count} / ${round.participant_count} answered`}</p>}
    {round?.round_closed && session.status === "live" && <Leaderboard entries={round.leaderboard} />}
    {roundError && <p role="alert">{roundError} <button type="button" className="text-link" onClick={() => { setLiveReady(false); setConnectionAttempt((value) => value + 1); }}>Reconnect</button></p>}
    {!(session.status === "live" && isLastQuestion) && <form action={action}>
      <input type="hidden" name="sessionId" value={session.id} /><input type="hidden" name="revision" value={session.revision} /><input type="hidden" name="intent" value={intent} />
      <button className="button" disabled={pending || waiting || !!roundError || !liveReady || staleControls}>{pending ? "Updating…" : intent === "start" ? "Start first question" : "Next question"}</button>
    </form>}
    {session.status === "live" && isLastQuestion && <p className="field-help">This is the final question. End the session after this round finishes.</p>}
    <form action={action} className="end-session-form">
      <input type="hidden" name="sessionId" value={session.id} /><input type="hidden" name="revision" value={session.revision} /><input type="hidden" name="intent" value="end" />
      <label><input type="checkbox" name="confirmEnd" value="yes" required disabled={pending} /> Confirm ending this session</label>
      <button className="button button-secondary" disabled={pending || waiting || !!roundError || !liveReady || staleControls}>End session</button>
    </form>
    {state.message && <p className={state.conflict ? "save-error" : "field-help"} role="status">{state.message}</p>}
  </section>;
}
