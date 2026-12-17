import type { Metadata } from "next";
import { SiteHeader } from "@/components/classroom/brand";
import { StudentJoin } from "@/components/classroom/student-join";

export const metadata: Metadata = { title: "Join a session" };
export default function JoinPage() {
  return <><SiteHeader /><main id="main-content" className="entry-page"><StudentJoin /></main></>;
}
