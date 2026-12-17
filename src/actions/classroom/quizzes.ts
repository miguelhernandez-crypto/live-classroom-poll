"use server";

import { redirect } from "next/navigation";
import { revalidatePath } from "next/cache";
import { requireHost } from "@/lib/supabase/require-host";
import { createClient } from "@/lib/supabase/server";
import { readQuizSubmission, type QuizActionState } from "@/lib/validation/classroom";

export async function saveQuiz(_previous: QuizActionState, form: FormData): Promise<QuizActionState> {
  await requireHost();
  const input = readQuizSubmission(form);
  if (!input.success) return { message: input.message };
  let result: { id: string; version: number; library_id: string };
  try {
    const client = await createClient();
    const { data, error } = await client.rpc("classroom_save_quiz", {
      quiz_payload: input.data, target_quiz: input.quizId, expected_version: input.version,
    });
    if (error || !data) {
      if (error?.code === "40001") return { message: "This quiz changed elsewhere. Your unsaved draft is still here. Open the saved version to compare before editing again.", conflict: true };
      if (error?.code === "55000") return { message: "Unable to update this quiz right now. Reopen it and try again." };
      return { message: "Unable to save this quiz. Check your connection and host access, then try again." };
    }
    result = data;
  } catch {
    return { message: "Unable to reach your classroom. Your unsaved draft is still here." };
  }
  revalidatePath("/host/quizzes");
  revalidatePath(`/host/quizzes/${result.library_id}`);
  if (input.quizId) revalidatePath(`/host/quizzes/${input.quizId}`);
  if (!input.quizId) redirect(`/host/quizzes/${result.library_id}?saved=1`);
  return { message: "Quiz saved.", success: true, version: result.version, quizId: result.id };
}
