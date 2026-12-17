import type { Metadata } from "next";
import Link from "next/link";
import { requireHost } from "@/lib/supabase/require-host";
import { QuizEditor } from "@/components/classroom/quiz-editor";

export const metadata: Metadata = { title: "Create a quiz" };
export default async function NewQuizPage() {
  await requireHost();
  return <><Link className="text-link" href="/host/quizzes">Back to my quizzes</Link><p className="eyebrow">SOMETHING WORTH ASKING</p><h1 className="host-title">Create a quiz</h1><p className="host-intro">Build a question at a time. Save a draft whenever you’re ready.</p><QuizEditor initialDraft={{ title: "", questions: [] }} /></>;
}
