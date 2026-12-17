import { createInterface } from "node:readline/promises";
import { stdin, stdout } from "node:process";
import { readFileSync, copyFileSync, writeFileSync, renameSync, existsSync, constants } from "node:fs";
import { fileURLToPath } from "node:url";

// Run explicitly from the student's Terminal when ready to test the quiz UI.
// This changes LOCAL application settings only, never either remote database.
const root = new URL("../", import.meta.url);
const active = new URL(".env.local", root);
const backup = new URL(".env.original-backend.local", root);
const temporary = new URL(".env.local.tmp", root);
const testUrl = "https://cgwzwbcpkzszvgxjsajj.supabase.co";

async function main() {
  console.log("Switch this classroom app to classroom-test for development. Stop its server first.");
  const current = readFileSync(active, "utf8");
  if (current.includes(testUrl)) {
    console.log("Local configuration already points to classroom-test. Rebuild/restart the website to use it.");
    return;
  }
  const terminal = createInterface({ input: stdin, output: stdout });
  let key;
  try { key = (await terminal.question("Paste classroom-test publishable key (sb_publishable_...): ")).trim(); }
  finally { terminal.close(); }
  if (!key.startsWith("sb_publishable_")) throw new Error("Use only the test project's publishable key. No settings changed.");
  const response = await fetch(`${testUrl}/auth/v1/settings`, {
    headers: { apikey: key }, signal: AbortSignal.timeout(10000),
  });
  if (!response.ok) throw new Error(`Test project key verification failed (HTTP ${response.status}). No settings changed.`);
  // Never overwrite the original backup on a later invocation.
  if (!existsSync(backup)) copyFileSync(active, backup, constants.COPYFILE_EXCL);
  let next = current;
  for (const [name, value] of [["NEXT_PUBLIC_SUPABASE_URL", testUrl], ["NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY", key]]) {
    const pattern = new RegExp(`^${name}=.*$`, "m");
    next = pattern.test(next) ? next.replace(pattern, () => `${name}=${value}`) : `${next.trimEnd()}\n${name}=${value}\n`;
  }
  writeFileSync(temporary, next, { mode: 0o600 });
  renameSync(temporary, active);
  console.log("Local classroom app now points to classroom-test. Original settings are preserved in ignored .env.original-backend.local.");
  console.log("Next: npm run build, then npm start. Register a TEST host account; original Kanban accounts are not copied into the test project.");
  console.log("Later restore: copy .env.original-backend.local back to .env.local, then rebuild/restart.");
  console.log(`Project folder: ${fileURLToPath(root)}`);
}

main().catch((error) => {
  console.error(error instanceof Error ? error.message : "Test-backend configuration failed.");
  process.exitCode = 1;
});
