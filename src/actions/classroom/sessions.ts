"use server";

import { redirect } from "next/navigation";
import { revalidatePath } from "next/cache";
import { requireHost } from "@/lib/supabase/require-host";
import { createClient } from "@/lib/supabase/server";
import { generateJoinCode } from "@/lib/classroom/join-code";
import { isUuid } from "@/lib/validation/classroom";
import { readSessionTarget, readSessionIntent, type SessionActionState } from "@/lib/validation/sessions";

export async function createSession(_previous: SessionActionState, form: FormData): Promise<SessionActionState> {
  await requireHost();
  const target = readSessionTarget(form, "quizId", "version");
  if (!target) return { message: "Open a valid saved quiz before hosting." };
  let sessionId: string | null = null;
  try {
    const client = await createClient();
    for (let attempt = 0; attempt < 5; attempt++) {
      const { data, error } = await client.rpc("classroom_create_session", {
        target_quiz: target.id, session_code: generateJoinCode(), expected_quiz_version: target.version,
      });
      if (!error && data) { sessionId = data; break; }
      if (error?.code === "23505") continue;
      if (error?.code === "40001") return { message: "The saved quiz changed. Reopen it before hosting.", conflict: true };
      if (error?.code === "22023") return { message: "Save at least one question with two to six choices and one correct answer per question. For an older hosted quiz, make an editable copy first." };
      return { message: "Unable to create a session. Check your connection and host access." };
    }
  } catch { return { message: "Unable to reach your classroom. Please try again." }; }
  if (!sessionId) return { message: "Unable to reserve a join code. Please try again." };
  revalidatePath(`/host/quizzes/${target.id}`);
  revalidatePath("/host/quizzes");
  redirect(`/host/sessions/${sessionId}`);
}

export async function copyQuiz(_previous: SessionActionState, form: FormData): Promise<SessionActionState> {
  await requireHost();
  const quizId = form.get("quizId");
  if (typeof quizId !== "string" || !isUuid(quizId)) return { message: "Open a valid quiz to copy it." };
  let copiedId: string;
  try {
    const client = await createClient();
    const { data, error } = await client.rpc("classroom_copy_quiz", { target_quiz: quizId });
    if (error || !data) return { message: "Unable to copy this quiz. Check your connection and host access." };
    copiedId = data;
  } catch { return { message: "Unable to reach your classroom. Please try again." }; }
  revalidatePath("/host/quizzes");
  redirect(`/host/quizzes/${copiedId}`);
}

export async function controlSession(_previous: SessionActionState, form: FormData): Promise<SessionActionState> {
  await requireHost();
  const target = readSessionTarget(form, "sessionId", "revision");
  const intent = readSessionIntent(form);
  if (!target || !intent) return { message: "Invalid session control. Reopen the session." };
  if (intent === "end" && form.get("confirmEnd") !== "yes") return { message: "Confirm that you want to end the session." };
  try {
    const client = await createClient();
    const operation = intent === "start" ? "classroom_start_session" : intent === "next" ? "classroom_advance_session" : "classroom_end_session";
    const { error } = await client.rpc(operation, { target_session: target.id, expected_revision: target.version });
    if (error) {
      if (error.code === "40001" || error.code === "55000") {
        revalidatePath(`/host/sessions/${target.id}`);
        return { message: "The session changed or that control is no longer available. Its saved state has been reloaded.", conflict: true };
      }
      return { message: "Unable to update the session. Check your connection and host access." };
    }
  } catch { return { message: "Unable to reach your classroom. Please try again." }; }
  revalidatePath(`/host/sessions/${target.id}`);
  revalidatePath("/host/quizzes");
  return { message: intent === "end" ? "Session ended and saved." : "Session updated." };
}
