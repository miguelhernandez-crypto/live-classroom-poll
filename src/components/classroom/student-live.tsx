"use client";

import { useEffect, useRef, useState } from "react";
import { getStudentClient } from "@/lib/supabase/student";
import { createSnapshotLoader } from "@/lib/classroom/student-sync";
import type { StudentSnapshot } from "@/types/database";

export function StudentLive({ sessionId, participantId }: { sessionId: string; participantId: string }) {
  const [snapshot, setSnapshot] = useState<StudentSnapshot | null>(null);
  const [connected, setConnected] = useState(false);
  const [ready, setReady] = useState(false);
  const [error, setError] = useState("");
  const [saving, setSaving] = useState(false);
  const [selected, setSelected] = useState<string | null>(null);
  const [attempt, setAttempt] = useState(0);
  const refresh = useRef<(() => Promise<void>) | null>(null);
  const trusted = useRef(false);

  useEffect(() => {
    const client = getStudentClient();
    let active = true;
    let subscribed = false;
    const loader = createSnapshotLoader(async () => {
      const result = await client.rpc("classroom_student_snapshot", { target_session: sessionId });
      if (result.error || !result.data) throw new Error("Unable to load your session. Reconnect to try again.");
      return result.data;
    }, (value) => {
      setSnapshot(value);
      setSelected(value.response?.choice_id ?? null);
    }, (isReady, message) => {
      if (!active) return;
      trusted.current = isReady && subscribed && navigator.onLine && document.visibilityState === "visible";
      setReady(trusted.current);
      setError(message ?? "");
    });
    refresh.current = () => loader.refresh();
    const channel = client.channel(`student-session:${sessionId}:${participantId}`, {
      config: { postgres_changes_options: { wait: true } },
    }).on("postgres_changes", {
      event: "UPDATE", schema: "public", table: "classroom_sessions", filter: `id=eq.${sessionId}`,
    }, (event) => {
      const revision = event.new.revision;
      void loader.refresh(typeof revision === "number" ? revision : -1);
    }).on("postgres_changes", {
      event: "INSERT", schema: "public", table: "classroom_responses", filter: `participant_id=eq.${participantId}`,
    }, () => { void loader.refresh(); })
      .subscribe((state) => {
        if (!active) return;
        subscribed = state === "SUBSCRIBED";
        setConnected(subscribed);
        if (subscribed) void loader.refresh();
        else {
          trusted.current = false;
          loader.invalidate();
          if (state === "CHANNEL_ERROR" || state === "TIMED_OUT") setError("Live connection interrupted. Reconnecting…");
        }
      });
    // Subscription is registered first; show current content during connection setup.
    void loader.refresh();
    function reconnect() {
      if (navigator.onLine && document.visibilityState === "visible") void loader.refresh();
      else { trusted.current = false; loader.invalidate(); }
    }
    window.addEventListener("online", reconnect);
    window.addEventListener("offline", reconnect);
    document.addEventListener("visibilitychange", reconnect);
    return () => {
      active = false; trusted.current = false; refresh.current = null;
      loader.dispose(); void client.removeChannel(channel);
      window.removeEventListener("online", reconnect);
      window.removeEventListener("offline", reconnect);
      document.removeEventListener("visibilitychange", reconnect);
    };
  }, [sessionId, participantId, attempt]);

  async function vote() {
    if (!snapshot?.question || !selected || !trusted.current || saving || snapshot.response) return;
    setSaving(true); setError("");
    try {
      const result = await getStudentClient().rpc("classroom_submit_vote", {
        target_session: sessionId, target_question: snapshot.question.id, selected_choice: selected,
      });
      if (result.error) {
        await refresh.current?.();
        throw new Error(result.error.code === "55000" ? "This question has closed or your answer is already saved." : "Unable to confirm your answer. Try again; duplicate answers won’t be created.");
      }
      await refresh.current?.();
    } catch (failure) { setError(failure instanceof Error ? failure.message : "Unable to confirm your answer."); }
    finally { setSaving(false); }
  }

  return <div className="student-live">
    <p className="connection-status" role="status">{connected && ready ? "● Live connection" : "Connecting to live session… Answers are paused until connected."}</p>
    {!snapshot ? <p role="status">Loading your session…</p> : snapshot.session.status === "ended" ? <div role="status"><h2>Session ended</h2><p>Thanks for taking part. Your saved answers are kept.</p></div>
      : snapshot.session.status === "lobby" ? <div role="status"><h2>Waiting for your host to start</h2><p>The question will appear here automatically.</p></div>
      : snapshot.question ? <>
        <h2 aria-live="polite">{snapshot.question.prompt}</h2>
        <fieldset disabled={!ready || saving || !!snapshot.response} className="student-answers">
          <legend>Choose one answer</legend>
          {snapshot.choices.map((choice, index) => <label key={choice.id} className={`student-answer ${selected === choice.id ? "is-selected" : ""}`}>
            <input type="radio" name={`question-${snapshot.question!.id}`} value={choice.id} checked={selected === choice.id} onChange={() => setSelected(choice.id)} />
            <span aria-hidden="true">{String.fromCharCode(65 + index)}</span><span>{choice.label}</span>
          </label>)}
        </fieldset>
        {snapshot.response ? <p className="vote-confirmation" role="status">Answer saved. Waiting for your host’s next question.</p>
          : <button className="button" disabled={!ready || !selected || saving} onClick={() => { void vote(); }}>{saving ? "Saving answer…" : "Submit answer"}</button>}
      </> : <p role="status">Loading the current question…</p>}
    {error && <p role="alert" className="form-error">{error}</p>}
    {(!connected || error) && <button className="button button-secondary" onClick={() => { setConnected(false); setReady(false); trusted.current = false; setAttempt((value) => value + 1); }}>Reconnect</button>}
  </div>;
}
