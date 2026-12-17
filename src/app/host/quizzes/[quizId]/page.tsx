import type { Metadata } from "next";
import Link from "next/link";
import { notFound } from "next/navigation";
import { loadQuiz } from "@/lib/classroom/queries";
import { isUuid } from "@/lib/validation/classroom";
import { QuizEditor } from "@/components/classroom/quiz-editor";

export const metadata: Metadata = { title: "Quiz editor" };
export default async function QuizPage({ params, searchParams }: {
  params: Promise<{ quizId: string }>; searchParams: Promise<{ saved?: string }>;
}) {
  const { quizId } = await params;
  if (!isUuid(quizId)) notFound();
  const result = await loadQuiz(quizId);
  if (!result) notFound();
  const { saved } = await searchParams;
  return <><Link className="text-link" href="/host/quizzes">Back to my quizzes</Link><p className="eyebrow">YOUR NEXT CONVERSATION</p><h1 className="host-title">Edit quiz</h1><p className="host-intro">Changes are saved when you select Save changes.</p><QuizEditor initialDraft={result.draft} quizId={result.quiz.id} initialVersion={result.quiz.version} libraryId={result.quiz.library_id} hasHistory={Boolean(result.quiz.locked_at) || result.quiz.id !== result.quiz.library_id} justSaved={saved === "1"} activeSessionId={result.activeSession?.id} /></>;
}
