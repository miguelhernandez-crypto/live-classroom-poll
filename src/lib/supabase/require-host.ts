import { cache } from "react";
import { redirect } from "next/navigation";
import { createClient } from "./server";
import { isPermanentHost } from "@/lib/validation/host";

/** React cache only deduplicates verification within the current server render. */
export const getHost = cache(async () => {
  const supabase = await createClient();
  const { data: { user }, error } = await supabase.auth.getUser();
  return !error && isPermanentHost(user) ? user : null;
});

export async function requireHost() {
  const host = await getHost();
  if (!host) redirect("/login");
  return host;
}
