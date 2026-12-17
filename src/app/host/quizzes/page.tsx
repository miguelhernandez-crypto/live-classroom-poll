import type { Metadata } from "next";
import { requireHost } from "@/lib/supabase/require-host";

export const metadata: Metadata = { title: "My quizzes" };
export default async function QuizzesPage() {
  const host = await requireHost();
  return <><p className="eyebrow">YOUR CLASSROOM</p><h1 className="host-title">My quizzes</h1><p className="host-intro">Signed in as {host.email}</p><section className="host-empty"><span className="entry-icon" aria-hidden="true">▥</span><h2>Your next great question starts here.</h2><p>Your host account is ready. Quiz creation opens soon.</p></section></>;
}
