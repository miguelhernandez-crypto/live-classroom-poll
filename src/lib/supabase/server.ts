import { createServerClient } from "@supabase/ssr";
import { cookies } from "next/headers";
import { getSupabaseConfig, HOST_AUTH_COOKIE } from "./config";
import type { Database } from "@/types/database";

export async function createClient() {
  const { url, publishableKey } = getSupabaseConfig();
  const cookieStore = await cookies();

  return createServerClient<Database>(url, publishableKey, {
    cookieOptions: { name: HOST_AUTH_COOKIE },
    cookies: {
      getAll: () => cookieStore.getAll(),
      setAll(updatedCookies) {
        try {
          for (const { name, value, options } of updatedCookies) {
            cookieStore.set(name, value, options);
          }
        } catch {
          // Server Components cannot write cookies. The auth-stage proxy will
          // refresh sessions before rendering; actions and handlers can write.
        }
      },
    },
  });
}
