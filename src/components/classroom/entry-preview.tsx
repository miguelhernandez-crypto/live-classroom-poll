import Link from "next/link";
import { SiteHeader } from "./brand";

/** Honest entry state until authentication and session admission are available. */
export function EntryPreview({ mode }: { mode: "host" | "student" }) {
  const host = mode === "host";
  return <><SiteHeader /><main id="main-content" className="entry-page"><section className="entry-panel"><span className={`entry-icon ${host ? "" : "student-icon"}`} aria-hidden="true">{host ? "▥" : "✳"}</span><p className="eyebrow">{host ? "THE HOST SPACE" : "THE STUDENT SPACE"}</p><h1>{host ? "Great questions start here." : "There’s room for your voice."}</h1><p>{host ? "Your space to create quizzes, bring your class together, and follow the conversation." : "You’ll join your teacher’s session with a six-character code and a nickname. No signup needed."}</p><div className="availability-notice" role="status"><strong>{host ? "Host sign-in opens soon" : "Student joining opens soon"}</strong><p>{host ? "The host space isn’t available yet. Please check back soon." : "Sessions aren’t available to join yet. Please check back with your teacher."}</p></div><Link className="button button-secondary" href="/">Back to home</Link></section></main></>;
}
