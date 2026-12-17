import { loadEnvFile } from "node:process";
import { getSupabaseConfig } from "../src/lib/supabase/config.ts";

// Read-only diagnostic: use the public key, never create users or records.
try {
  try {
    loadEnvFile(".env.local");
  } catch (error) {
    if (error.code !== "ENOENT") throw error;
  }

  const { url, publishableKey } = getSupabaseConfig();
  for (const [label, path] of [
    ["Authentication", "/auth/v1/settings"],
    // The REST OpenAPI root requires a secret key; it cannot validate public keys.
    ["Authentication health", "/auth/v1/health"],
  ]) {
    const response = await fetch(`${url}${path}`, {
      headers: { apikey: publishableKey },
      signal: AbortSignal.timeout(10000),
    });
    if (!response.ok) {
      throw new Error(`${label} check failed (HTTP ${response.status}). Check the project URL, key, and project status.`);
    }
    console.log(`${label}: reachable (HTTP ${response.status}).`);
  }
  console.log("Classroom data access: not tested; classroom migrations are not implemented yet.");
  console.log("Read-only checks only. No users, tables or records were created.");
} catch (error) {
  // Do not print response bodies, headers, keys or full network error objects.
  console.error(error instanceof Error ? error.message : "Supabase connection check failed.");
  process.exitCode = 1;
}
