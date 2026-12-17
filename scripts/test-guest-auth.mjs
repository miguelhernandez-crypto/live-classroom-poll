import assert from "node:assert/strict";
import { createInterface } from "node:readline/promises";
import { stdin, stdout } from "node:process";
import { createClient } from "@supabase/supabase-js";
import { isPermanentHost } from "../src/lib/validation/host.ts";

// Deliberately fixed to the separate test project confirmed in the dashboard.
// Do NOT load .env.local or accept a caller-supplied production URL.
const testUrl = "https://cgwzwbcpkzszvgxjsajj.supabase.co";

function requireSuccess(result, label) {
  if (result.error) {
    throw new Error(`${label} failed (${result.error.code ?? "connection error"}). Check the test project's anonymous sign-in setting and connection.`);
  }
  return result.data;
}

async function checkKanbanIsolation(client) {
  for (const table of ["users", "boards", "board_members", "columns", "cards"]) {
    const rows = requireSuccess(await client.from(table).select("*").limit(1), `${table} read check`);
    assert.equal(rows.length, 0, `FAIL: guest can read ${table} records`);
  }
  const { error } = await client.rpc("create_board", { board_name: "Guest access check must fail" });
  assert.ok(error && ["23503", "42501"].includes(error.code),
    "FAIL: expected board creation to be denied by permissions or missing guest profile");
}

async function main() {
  console.log("Target: classroom-test only. This creates ONE anonymous test identity; no production configuration is loaded.");
  console.log("Enable anonymous sign-in in classroom-test before running. Do not paste a secret/service-role key.");
  let key = process.env.CLASSROOM_TEST_PUBLISHABLE_KEY?.trim();
  if (!key) {
    const terminal = createInterface({ input: stdin, output: stdout });
    try {
      key = (await terminal.question("Paste classroom-test publishable key (sb_publishable_...): ")).trim();
    } finally {
      terminal.close();
    }
  }
  assert.ok(key.startsWith("sb_publishable_"), "Use the test project's publishable key only.");

  const guest = createClient(testUrl, key, {
    auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
  });
  const signedIn = requireSuccess(await guest.auth.signInAnonymously(), "Anonymous sign-in");
  assert.ok(signedIn.session, "FAIL: no anonymous session issued");
  let { user } = requireSuccess(await guest.auth.getUser(), "Provider identity verification");
  assert.equal(user.is_anonymous, true, "FAIL: provider did not mark identity anonymous");
  assert.equal(isPermanentHost(user), false, "FAIL: verified anonymous identity passed host guard");
  console.log("PASS: real anonymous sign-in and provider verification; application host guard rejects the identity.");

  await checkKanbanIsolation(guest);
  const write = await guest.from("users").insert({
    id: user.id, email: "guest-api-check@example.invalid", name: "Guest API Check",
  });
  assert.equal(write.error?.code, "42501", "FAIL: raw profile insertion was not denied by permissions");
  console.log("PASS: authenticated anonymous token sees no Kanban rows and cannot create a board or profile.");

  requireSuccess(await guest.auth.updateUser({ data: { role: "host", is_anonymous: false, name: "Guest API Check" } }), "Guest metadata update");
  ({ user } = requireSuccess(await guest.auth.getUser(), "Updated provider identity verification"));
  assert.equal(user.is_anonymous, true, "FAIL: editable metadata changed authoritative anonymous identity");
  assert.equal(isPermanentHost(user), false, "FAIL: metadata granted host access");
  await checkKanbanIsolation(guest);
  console.log("PASS: editable metadata cannot grant host or Kanban permissions.");
  console.log("PASS: real-token guest API checks completed in classroom-test.");
  console.log("One anonymous test identity remains in the TEST project's Auth users. No token was logged/saved; no production records were changed.");
  console.log("Read checks supplement the populated-fixture SQL tests; they do not independently prove populated-row isolation.");
}

main().catch((error) => {
  // Only our safe assertion/check messages; never print SDK objects or tokens.
  console.error(error instanceof Error ? error.message : "Guest API check failed.");
  process.exitCode = 1;
});
