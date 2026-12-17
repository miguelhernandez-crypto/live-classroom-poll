import { createServerClient } from "@supabase/ssr";
import { NextResponse, type NextRequest } from "next/server";
import { getSupabaseConfig, HOST_AUTH_COOKIE } from "./config";
import type { Database } from "@/types/database";

/** Refresh cookies before rendering; protected pages also verify the user. */
export async function updateSession(request: NextRequest) {
  const { url, publishableKey } = getSupabaseConfig();
  let response = NextResponse.next({ request });

  const supabase = createServerClient<Database>(url, publishableKey, {
    cookieOptions: { name: HOST_AUTH_COOKIE },
    cookies: {
      getAll: () => request.cookies.getAll(),
      setAll(updatedCookies) {
        for (const { name, value } of updatedCookies) {
          request.cookies.set(name, value);
        }
        // Keep cookies from earlier writes in this same refresh operation.
        const previousCookies = response.cookies.getAll();
        response = NextResponse.next({ request });
        for (const cookie of previousCookies) response.cookies.set(cookie);
        for (const { name, value, options } of updatedCookies) {
          response.cookies.set(name, value, options);
        }
      },
    },
  });

  await supabase.auth.getClaims();
  // Never cache a response that might contain refreshed session cookies.
  response.headers.set("Cache-Control", "private, no-store");
  response.headers.set("Pragma", "no-cache");
  response.headers.set("Expires", "0");
  return response;
}
