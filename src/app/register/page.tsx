import type { Metadata } from "next";
import { redirect } from "next/navigation";
import { getHost } from "@/lib/supabase/require-host";
import { AuthForm } from "@/components/auth/auth-form";
import { SiteHeader } from "@/components/classroom/brand";

export const metadata: Metadata = { title: "Create a host account" };
export default async function RegisterPage() {
  if (await getHost()) redirect("/host/quizzes");
  return <><SiteHeader /><main id="main-content" className="entry-page"><section className="entry-panel"><p className="eyebrow">THE HOST SPACE</p><AuthForm mode="register" /></section></main></>;
}
