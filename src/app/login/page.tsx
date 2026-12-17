import type { Metadata } from "next";
import { EntryPreview } from "@/components/classroom/entry-preview";

export const metadata: Metadata = { title: "Host space" };
export default function LoginPage() { return <EntryPreview mode="host" />; }
