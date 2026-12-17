import type { Metadata } from "next";
import "./globals.css";

export const metadata: Metadata = {
  title: { default: "Classroom Live — Every voice in the room", template: "%s | Classroom Live" },
  description: "A simpler way to ask, participate, and understand. Live classroom polls and multiple-choice quizzes for teachers and students.",
};

export default function RootLayout({ children }: Readonly<{ children: React.ReactNode }>) {
  return <html lang="en"><body><a className="skip-link" href="#main-content">Skip to content</a>{children}</body></html>;
}
