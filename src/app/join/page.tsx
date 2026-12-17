import type { Metadata } from "next";
import { EntryPreview } from "@/components/classroom/entry-preview";

export const metadata: Metadata = { title: "Join a session" };
export default function JoinPage() { return <EntryPreview mode="student" />; }
