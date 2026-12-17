"use client";

import { createClient, type SupabaseClient } from "@supabase/supabase-js";
import { getSupabaseConfig } from "./config";
import type { Database } from "@/types/database";

let studentClient: SupabaseClient<Database> | undefined;
/** Browser local storage only: never read or replace host authentication cookies. */
export function getStudentClient() {
  if (typeof window === "undefined") throw new Error("Student authentication requires a browser.");
  if (!studentClient) {
    const { url, publishableKey } = getSupabaseConfig();
    studentClient = createClient<Database>(url, publishableKey, {
      auth: { storageKey: "classroom-student-auth", persistSession: true, autoRefreshToken: true, detectSessionInUrl: false },
    });
  }
  return studentClient;
}

let signingIn: Promise<string> | undefined;
export function ensureStudentIdentity(): Promise<string> {
  if (signingIn) return signingIn;
  signingIn = (async () => {
    const client = getStudentClient();
    const saved = await client.auth.getSession();
    if (saved.error) throw new Error("Unable to restore student sign-in. Please try again.");
    if (saved.data.session) {
      const verified = await client.auth.getUser();
      if (verified.error || !verified.data.user?.is_anonymous) throw new Error("Unable to verify student sign-in. Please try again.");
      return verified.data.user.id;
    }
    const result = await client.auth.signInAnonymously();
    if (result.error || !result.data.user?.is_anonymous) throw new Error("Student sign-in is unavailable. Please try again shortly.");
    return result.data.user.id;
  })().finally(() => { signingIn = undefined; });
  return signingIn;
}
