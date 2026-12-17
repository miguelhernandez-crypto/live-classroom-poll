import { createClient } from "@/lib/supabase/server";
import { requireHost } from "@/lib/supabase/require-host";
import type { AnswerChoice } from "@/types/database";

export async function listQuizzes() {
  const host = await requireHost();
  const client = await createClient();
  const { data, error } = await client.from("classroom_quizzes").select("*")
    .eq("owner_id", host.id).eq("archived", false).order("updated_at", { ascending: false });
  if (error) throw new Error("Unable to load quizzes.");
  return data;
}

export async function loadQuiz(quizId: string, historical = false) {
  const host = await requireHost();
  const client = await createClient();
  const source = await client.from("classroom_quizzes").select("*")
    .eq("id", quizId).eq("owner_id", host.id).maybeSingle();
  if (source.error) throw new Error("Unable to load this quiz.");
  if (!source.data) return null;
  const latest = historical ? source : await client.from("classroom_quizzes").select("*")
    .eq("library_id", source.data.library_id).eq("archived", false).eq("owner_id", host.id).maybeSingle();
  if (latest.error) throw new Error("Unable to load this quiz.");
  const quiz = latest.data;
  if (!quiz) return null;
  const { data: questions, error: questionError } = await client.from("classroom_questions")
    .select("*").eq("quiz_id", quiz.id).order("position");
  if (questionError) throw new Error("Unable to load quiz questions.");
  let choices: AnswerChoice[] = [];
  if (questions.length) {
    const result = await client.from("classroom_answer_choices").select("*")
      .in("question_id", questions.map((question) => question.id)).order("position");
    if (result.error) throw new Error("Unable to load answer choices.");
    choices = result.data;
  }
  const answerKey = await client.rpc("classroom_quiz_answer_key", { target_quiz: quiz.id });
  if (answerKey.error) throw new Error("Unable to load quiz answer keys.");
  const revisions = await client.from("classroom_quizzes").select("id").eq("library_id", quiz.library_id).eq("owner_id", host.id);
  if (revisions.error) throw new Error("Unable to load quiz sessions.");
  const active = await client.from("classroom_sessions").select("id")
    .in("quiz_id", revisions.data.map((revision) => revision.id)).in("status", ["lobby", "live"]).maybeSingle();
  if (active.error) throw new Error("Unable to load the active session.");
  return { quiz, questions, choices, activeSession: active.data, draft: { title: quiz.title, questions: questions.map((question) => ({
    correctIndex: answerKey.data[question.id] ? choices.filter((choice) => choice.question_id === question.id).findIndex((choice) => choice.id === answerKey.data[question.id]) : null,
    prompt: question.prompt, choices: choices.filter((choice) => choice.question_id === question.id).map((choice) => choice.label),
  })) } };
}

export async function loadHostSession(sessionId: string) {
  await requireHost();
  const client = await createClient();
  const { data: session, error } = await client.from("classroom_sessions").select("*").eq("id", sessionId).maybeSingle();
  if (error) throw new Error("Unable to load this session.");
  if (!session) return null;
  const content = await loadQuiz(session.quiz_id, true);
  return content ? { session, ...content } : null;
}
