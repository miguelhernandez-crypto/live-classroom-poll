// Localhost cookies ignore port numbers: isolate this app from the Kanban login.
export const HOST_AUTH_COOKIE = "classroom-host-auth";

/** Read only public settings; never pass an administrative key to these clients. */
export function getSupabaseConfig() {
  // Next.js needs literal environment references to include public browser values.
  const url = process.env.NEXT_PUBLIC_SUPABASE_URL?.trim();
  const publishableKey = process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY?.trim();

  if (!url || !publishableKey) {
    throw new Error(
      "Supabase is not configured. Add the project URL and publishable key to .env.local, then restart Next.js.",
    );
  }

  let projectUrl: URL;
  try {
    projectUrl = new URL(url);
  } catch {
    throw new Error("NEXT_PUBLIC_SUPABASE_URL must be a valid HTTPS project URL.");
  }

  if (
    projectUrl.protocol !== "https:" ||
    projectUrl.username ||
    projectUrl.password ||
    projectUrl.pathname !== "/" ||
    projectUrl.search ||
    projectUrl.hash ||
    projectUrl.hostname === "your-project.supabase.co"
  ) {
    throw new Error("Use the real hosted Supabase HTTPS project URL, without a path or credentials.");
  }

  if (!publishableKey.startsWith("sb_publishable_")) {
    throw new Error("Use a Supabase publishable key starting with sb_publishable_, never a secret or service-role key.");
  }

  return { url: projectUrl.origin, publishableKey };
}
