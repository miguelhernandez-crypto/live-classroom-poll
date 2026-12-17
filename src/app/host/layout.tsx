import Link from "next/link";
import { Brand } from "@/components/classroom/brand";
import { LogoutButton } from "@/components/auth/logout-button";
import { requireHost } from "@/lib/supabase/require-host";

export default async function HostLayout({ children }: { children: React.ReactNode }) {
  await requireHost();
  return <><header className="site-header host-site-header"><Brand /><nav aria-label="Host navigation"><Link href="/host/quizzes">My quizzes</Link><Link href="/host/history">Session history</Link><LogoutButton /></nav></header><main id="main-content" className="host-main">{children}</main></>;
}
