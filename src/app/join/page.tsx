import type { Metadata } from "next";
import { SiteHeader } from "@/components/classroom/brand";
import { StudentJoin } from "@/components/classroom/student-join";
import { normalizeStudentCode } from "@/lib/validation/student";

export const metadata: Metadata = { title: "Join a session" };
export default async function JoinPage({ searchParams }: { searchParams: Promise<{ code?: string | string[] }> }) {
  const { code } = await searchParams;
  const initialCode = typeof code === "string" ? normalizeStudentCode(code) ?? "" : "";
  return <><SiteHeader /><main id="main-content" className="entry-page"><StudentJoin key={initialCode} initialCode={initialCode} /></main></>;
}
