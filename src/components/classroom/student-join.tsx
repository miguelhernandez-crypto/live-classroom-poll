"use client";

import { useEffect, useState, type FormEvent } from "react";
import { getStudentClient, ensureStudentIdentity } from "@/lib/supabase/student";
import { readStudentJoin } from "@/lib/validation/student";
import type { ClassroomSession, Participant } from "@/types/database";

const LAST_SESSION = "classroom-student-last-session";
type Membership = { session: ClassroomSession; participant: Participant };

async function loadMembership(sessionId: string, userId: string): Promise<Membership> {
  const client = getStudentClient();
  const [session, participant] = await Promise.all([
    client.from("classroom_sessions").select("*").eq("id", sessionId).single(),
    client.from("classroom_participants").select("*").eq("session_id", sessionId).eq("auth_user_id", userId).single(),
  ]);
  if (session.error || participant.error) throw new Error("Unable to restore this session. Try joining again with your code.");
  return { session: session.data, participant: participant.data };
}

export function StudentJoin() {
  const [code, setCode] = useState("");
  const [nickname, setNickname] = useState("");
  const [membership, setMembership] = useState<Membership | null>(null);
  const [busy, setBusy] = useState(true);
  const [message, setMessage] = useState("");

  useEffect(() => {
    let active = true;
    async function restore() {
      try {
        const sessionId = window.localStorage.getItem(LAST_SESSION);
        if (!sessionId) return;
        const client = getStudentClient();
        const saved = await client.auth.getSession();
        if (saved.error) throw new Error("Unable to restore student sign-in. Try again.");
        if (!saved.data.session) return;
        const verified = await client.auth.getUser();
        if (verified.error || !verified.data.user?.is_anonymous) throw new Error("Unable to verify student sign-in. Try again.");
        const restored = await loadMembership(sessionId, verified.data.user.id);
        if (active) setMembership(restored);
      } catch (error) {
        if (active) setMessage(error instanceof Error ? error.message : "Unable to restore student session.");
      } finally { if (active) setBusy(false); }
    }
    void restore();
    return () => { active = false; };
  }, []);

  async function join(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const input = readStudentJoin(code, nickname);
    if (input.error) { setMessage(input.error); return; }
    setBusy(true); setMessage("");
    try {
      const userId = await ensureStudentIdentity();
      const result = await getStudentClient().rpc("classroom_join_session", {
        session_code: input.sessionCode, student_nickname: input.studentNickname,
      });
      if (result.error) {
        if (result.error.code === "23505") throw new Error("That nickname is taken. Choose another nickname.");
        if (result.error.code === "22023") throw new Error("Session unavailable. Check the code with your host.");
        throw new Error("Unable to join right now. Please try again.");
      }
      // Show successful admission even if the browser blocks remembering the pointer.
      const joined = await loadMembership(result.data, userId);
      setMembership(joined);
      try { window.localStorage.setItem(LAST_SESSION, joined.session.id); } catch { /* Identity storage may be restricted. */ }
    } catch (error) { setMessage(error instanceof Error ? error.message : "Unable to join right now."); }
    finally { setBusy(false); }
  }

  function chooseAnother() {
    try { window.localStorage.removeItem(LAST_SESSION); } catch { /* Form remains usable. */ }
    setMembership(null); setMessage("");
  }

  return <section className="entry-panel student-join-panel">
    <p className="eyebrow">THE STUDENT SPACE</p>
    {membership ? <>
      <h1>{membership.session.status === "ended" ? "Session ended" : "You’re in!"}</h1>
      <p>Joined as <strong>{membership.participant.nickname}</strong> · Code <strong>{membership.session.join_code}</strong></p>
      <div className="availability-notice" role="status">
        <strong>{membership.session.status === "ended" ? "Thanks for taking part." : membership.session.status === "lobby" ? "Waiting for your host to start." : "Your session is live."}</strong>
        <p>Your place is saved in this browser. Answering questions and automatic live updates are coming in the next steps.</p>
      </div>
      <button className="button button-secondary" onClick={chooseAnother}>Join another session</button>
    </> : <>
      <h1>Join your classroom</h1><p>Enter your host’s code and choose a nickname. No account signup needed.</p>
      <form onSubmit={join} className="student-join-form" aria-busy={busy}>
        <label htmlFor="session-code">Session code</label>
        <input id="session-code" name="code" value={code} onChange={(event) => setCode(event.target.value)} autoCapitalize="characters" autoComplete="off" spellCheck={false} maxLength={6} required disabled={busy} placeholder="ABC234" />
        <label htmlFor="student-nickname">Nickname</label>
        <input id="student-nickname" name="nickname" value={nickname} onChange={(event) => setNickname(event.target.value)} autoComplete="off" required disabled={busy} aria-describedby="nickname-help" />
        <small id="nickname-help">1–40 characters. Your host can see your nickname and answers.</small>
        <button className="button" disabled={busy}>{busy ? "Connecting…" : "Join session"}</button>
      </form>
    </>}
    {message && <p role="alert" className="form-error">{message}</p>}
  </section>;
}
