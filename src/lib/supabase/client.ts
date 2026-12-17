import { createBrowserClient } from "@supabase/ssr";
import { getSupabaseConfig, HOST_AUTH_COOKIE } from "./config";
import type { Database } from "@/types/database";

export function createClient() {
  const { url, publishableKey } = getSupabaseConfig();
  return createBrowserClient<Database>(url, publishableKey, {
    cookieOptions: { name: HOST_AUTH_COOKIE },
  });
}
