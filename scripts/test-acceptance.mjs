import assert from "node:assert/strict";
import { randomBytes, randomInt, randomUUID } from "node:crypto";
import { fileURLToPath } from "node:url";
import { createClient } from "@supabase/supabase-js";
import { createServerClient } from "@supabase/ssr";
import { isPermanentHost } from "../src/lib/validation/host.ts";

// Fixed isolated destination. Never accept a production URL or administrative key.
const TEST_URL = "https://cgwzwbcpkzszvgxjsajj.supabase.co";
const APP_URL = "http://127.0.0.1:3001";
const clients = [];
let key;

function success(result, label) {
  if (result.error) throw new Error(`${label} failed (${result.error.code ?? "connection error"}).`);
  return result.data;
}
function denied(result, codes, label) {
  assert.ok(result.error && codes.includes(result.error.code), `${label}: expected denial, received ${result.error?.code ?? "success"}.`);
}
function makeClient() {
  const client = createClient(TEST_URL, key, {
    auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
    global: { fetch: (url, options) => fetch(url, { ...options, signal: AbortSignal.timeout(20000) }) },
  });
  clients.push(client);
  return client;
}
async function host(role, runId) {
  const client = makeClient();
  const data = success(await client.auth.signUp({
    email: `classroom-qa-${role}-${runId}@example.com`,
    password: randomBytes(24).toString("base64url") + "Aa9!",
    options: { data: { name: `Classroom QA ${role}` } },
  }), `${role} test account creation`);
  assert.ok(data.session && isPermanentHost(data.user), "Test hosts need Confirm email OFF in classroom-test.");
  return client;
}
async function student() {
  const client = makeClient();
  const data = success(await client.auth.signInAnonymously(), "Anonymous test sign-in");
  assert.equal(data.user?.is_anonymous, true, "Provider anonymous identity check failed.");
  return client;
}
async function rpc(client, name, args) { return success(await client.rpc(name, args), name); }
async function snapshot(client, id) { return rpc(client, "classroom_student_snapshot", { target_session: id }); }
function joinCode() {
  const alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
  return Array.from({ length: 6 }, () => alphabet[randomInt(alphabet.length)]).join("");
}
async function createSession(client, quizId, version) {
  for (let attempt = 0; attempt < 5; attempt++) {
    const code = joinCode();
    const result = await client.rpc("classroom_create_session", { target_quiz: quizId, session_code: code, expected_quiz_version: version });
    if (result.error?.code === "23505") continue;
    return { id: success(result, "Create test session"), code };
  }
  throw new Error("Unable to reserve a test code.");
}
async function cookieFor(client) {
  const { session } = success(await client.auth.getSession(), "Test session read");
  assert.ok(session, "Missing test sign-in.");
  const jar = new Map();
  const server = createServerClient(TEST_URL, key, {
    cookieOptions: { name: "classroom-host-auth" },
    cookies: {
      getAll: () => [...jar].map(([name, value]) => ({ name, value })),
      setAll: (cookies) => { for (const cookie of cookies) jar.set(cookie.name, cookie.value); },
    },
  });
  clients.push(server);
  success(await server.auth.setSession({ access_token: session.access_token, refresh_token: session.refresh_token }), "Test cookie creation");
  return [...jar].filter(([, value]) => value).map(([name, value]) => `${name}=${value}`).join("; ");
}
async function appRequest(client, path) {
  return fetch(APP_URL + path, { redirect: "manual", headers: client ? { Cookie: await cookieFor(client) } : {}, signal: AbortSignal.timeout(20000) });
}
async function observe(client, sessionId, suffix) {
  const seen = new Set();
  const waiting = new Set();
  let channel;
  await new Promise((resolve, reject) => {
    const timeout = setTimeout(() => reject(new Error("Realtime subscription timed out. Check test-project Realtime/network access.")), 15000);
    channel = client.channel(`qa-session-${suffix}`, { config: { postgres_changes_options: { wait: true } } })
      .on("postgres_changes", { event: "UPDATE", schema: "public", table: "classroom_sessions", filter: `id=eq.${sessionId}` }, (event) => {
        seen.add(event.new.revision);
        for (const listener of waiting) if (seen.has(listener.revision)) { clearTimeout(listener.timeout); waiting.delete(listener); listener.resolve(); }
      }).subscribe((state) => {
        if (state === "SUBSCRIBED") { clearTimeout(timeout); resolve(); }
        else if (state === "CHANNEL_ERROR" || state === "TIMED_OUT") { clearTimeout(timeout); reject(new Error(`Realtime ${state}. Check test-project publication/network access.`)); }
      });
  });
  return {
    waitFor(revision) {
      if (seen.has(revision)) return Promise.resolve();
      return new Promise((resolve, reject) => {
        const listener = { revision, resolve, timeout: setTimeout(() => { waiting.delete(listener); reject(new Error(`Realtime revision ${revision} was not received.`)); }, 15000) };
        waiting.add(listener);
      });
    },
    async stop() { await client.removeChannel(channel); },
  };
}

async function checkKanbanRegression(owner, outsider, guest) {
  const ownerUser = success(await owner.auth.getUser(), "Owner provider verification").user;
  const otherUser = success(await outsider.auth.getUser(), "Member provider verification").user;
  success(await owner.from("users").select("id").eq("id", ownerUser.id).single(), "Permanent profile trigger");
  const board = await rpc(owner, "create_board", { board_name: "Classroom QA synthetic regression" });
  try {
    assert.equal(success(await outsider.from("boards").select("id").eq("id", board), "Private board read").length, 0, "Outsider read a private Kanban board.");
    denied(await outsider.rpc("rename_board", { target_board: board, board_name: "Denied" }), ["42501"], "Kanban owner guard");
    assert.equal(await rpc(owner, "invite_board_member", { target_board: board, member_email: otherUser.email }), "added", "Membership insertion failed.");
    assert.equal(success(await outsider.from("boards").select("id").eq("id", board), "Member board read").length, 1, "Member cannot read their board.");
    const columns = success(await owner.from("columns").select("id").eq("board_id", board).order("position"), "Default column read");
    assert.equal(columns.length, 3, "Default Kanban columns were not created.");
    const review = await rpc(owner, "add_column", { target_board: board, column_title: "QA Review" });
    const card = await rpc(owner, "create_card", { target_board: board, target_column: columns[0].id,
      card_title: "QA card", card_description: "Synthetic test record", card_assignee: otherUser.id, card_due_date: "2026-12-31" });
    await rpc(owner, "move_card", { target_board: board, target_card: card, source_column: columns[0].id,
      target_column: review, target_index: 0, expected_source: [card], expected_destination: [] });
    const moved = success(await owner.from("cards").select("column_id,description").eq("id", card).single(), "Moved card read");
    assert.equal(moved.column_id, review, "Card movement failed.");
    assert.equal(moved.description, "Synthetic test record", "Card movement changed task metadata.");
    await rpc(owner, "remove_board_member", { target_board: board, target_user: otherUser.id });
    assert.equal(success(await owner.from("cards").select("assignee_id").eq("id", card).single(), "Reassignment read").assignee_id, ownerUser.id, "Member removal did not preserve/reassign cards.");
    assert.equal(success(await outsider.from("boards").select("id").eq("id", board), "Removed member read").length, 0, "Removed member still sees board.");
    // These reads run while permanent profiles, board, columns, members and a card exist.
    for (const table of ["users", "boards", "board_members", "columns", "cards"]) {
      assert.equal(success(await guest.from(table).select("*").limit(1), `${table} populated isolation read`).length, 0, `Guest can read ${table}.`);
    }
  } finally {
    // Delete only the board created by this test, through its ordinary owner RPC.
    await rpc(owner, "delete_board", { target_board: board });
  }
}

async function main() {
  process.loadEnvFile(fileURLToPath(new URL("../.env.local", import.meta.url)));
  assert.equal(process.env.NEXT_PUBLIC_SUPABASE_URL?.replace(/\/$/, ""), TEST_URL, "Refusing to run: the local app must target classroom-test.");
  key = process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY?.trim();
  assert.ok(key?.startsWith("sb_publishable_"), "A test-project publishable key is required.");
  if (process.argv.includes("--check-config")) { console.log("PASS: fixed classroom-test destination and local public configuration verified; no network requests or records created."); return; }
  console.log("Target: classroom-test ONLY. Uses the local public configuration; no keys or tokens are printed/saved.");
  console.log("Creates 2 QA hosts, 3 anonymous identities, 2 quizzes and 2 sessions in TEST. These test records remain afterward.");
  console.log("Keep npm start running in another Terminal tab. This takes about 1–2 minutes, including a real 30-second deadline check.");
  assert.equal((await appRequest(null, "/join")).status, 200, "Start the local classroom website with npm start before this test.");
  const settingsResult = await fetch(TEST_URL + "/auth/v1/settings", { headers: { apikey: key }, signal: AbortSignal.timeout(20000) });
  assert.equal(settingsResult.status, 200, "Test Auth settings are unavailable.");
  const settings = await settingsResult.json();
  assert.equal(settings.mailer_autoconfirm, true, "Confirm email must be OFF in classroom-test; stopping before creating accounts.");
  assert.equal(settings.disable_signup, false, "Test-project signups must be enabled.");

  const runId = randomBytes(6).toString("hex");
  // Sequential Auth creation stays within the provider's burst limits.
  const owner = await host("owner", runId);
  const outsider = await host("outsider", runId);
  const guests = [];
  for (let index = 0; index < 3; index++) guests.push(await student());
  const payload = { title: `QA game ${runId}`, questions: [1, 2, 3].map((number) => ({ prompt: `QA original question ${number} ${runId}`, choices: ["Correct", "Wrong"], correctIndex: 0 })) };
  const quiz = await rpc(owner, "classroom_save_quiz", { quiz_payload: payload, target_quiz: null, expected_version: null });
  const session = await createSession(owner, quiz.id, quiz.version);
  const questions = success(await owner.from("classroom_questions").select("*").eq("quiz_id", quiz.id).order("position"), "Owner question read");
  const choices = success(await owner.from("classroom_answer_choices").select("*").in("question_id", questions.map((question) => question.id)).order("position"), "Owner choice read");
  const choice = (question, position = 0) => choices.find((option) => option.question_id === question.id && option.position === position).id;
  const voteArgs = (question, position = 0) => ({ target_session: session.id, target_question: question.id, selected_choice: choice(question, position) });

  assert.equal((await snapshot(guests[0], session.id)), null, "An unjoined guest saw a session snapshot.");
  denied(await guests[0].rpc("classroom_submit_vote", voteArgs(questions[0])), ["42501"], "Unjoined voting");
  assert.equal(success(await outsider.from("classroom_quizzes").select("id").eq("id", quiz.id), "Outsider RLS read").length, 0, "Another host read the owner's quiz.");
  denied(await outsider.rpc("classroom_save_quiz", { quiz_payload: payload, target_quiz: quiz.id, expected_version: quiz.version }), ["42501"], "Outsider quiz editing");
  denied(await guests[0].rpc("classroom_save_quiz", { quiz_payload: payload }), ["42501"], "Guest quiz creation");
  denied(await owner.rpc("classroom_save_quiz", { quiz_payload: payload, target_quiz: quiz.id, expected_version: 999 }), ["40001"], "Stale quiz editing");
  for (let index = 0; index < guests.length; index++) await rpc(guests[index], "classroom_join_session", { session_code: session.code, student_nickname: `QA Player ${index + 1}` });
  assert.equal(await rpc(guests[0], "classroom_join_session", { session_code: session.code, student_nickname: "Should not rename" }), session.id, "Join retry changed membership.");
  denied(await guests[0].from("classroom_responses").insert({ session_id: session.id, quiz_id: quiz.id, participant_id: randomUUID(), question_id: questions[0].id, choice_id: choice(questions[0]) }), ["42501"], "Raw response insertion");
  console.log("PASS: real-token owner/outsider/guest permissions, stale saves and idempotent joining.");

  let observer = await observe(guests[0], session.id, runId);
  await rpc(owner, "classroom_start_session", { target_session: session.id, expected_revision: 0 });
  await observer.waitFor(1);
  assert.equal((await snapshot(guests[0], session.id)).question.id, questions[0].id, "Live question snapshot mismatch.");
  assert.equal(success(await guests[0].from("classroom_questions").select("id").eq("id", questions[1].id), "Future question read").length, 0, "Future question leaked.");
  const repeated = await Promise.all([guests[0].rpc("classroom_submit_vote", voteArgs(questions[0])), guests[0].rpc("classroom_submit_vote", voteArgs(questions[0]))]);
  const first = success(repeated[0], "Concurrent same-answer request");
  assert.equal(success(repeated[1], "Concurrent same-answer retry"), first, "Same-answer requests created separate votes.");
  const raced = await Promise.all([guests[1].rpc("classroom_submit_vote", voteArgs(questions[0], 0)), guests[1].rpc("classroom_submit_vote", voteArgs(questions[0], 1))]);
  assert.equal(raced.filter((result) => !result.error).length, 1, "Two different concurrent answers were accepted.");
  assert.equal(raced.filter((result) => result.error?.code === "55000").length, 1, "Changed-answer race denial was unexpected.");
  const partial = await snapshot(guests[0], session.id);
  assert.equal(partial.round_closed, false, "Round ended before every student answered.");
  assert.equal(partial.correct_choice_id, null, "Correct answer leaked early.");
  assert.deepEqual(partial.leaderboard, [], "Unfinished-round scores leaked.");
  await rpc(guests[2], "classroom_submit_vote", voteArgs(questions[0]));
  await observer.waitFor(2);
  const closed = await snapshot(guests[0], session.id);
  assert.equal(closed.close_reason, "all_answered", "Final answer did not close the round.");
  assert.equal(closed.leaderboard.length, 3, "Leaderboard lost students.");
  for (let index = 1; index < closed.leaderboard.length; index++) assert.ok(closed.leaderboard[index - 1].points >= closed.leaderboard[index].points, "Leaderboard order is incorrect.");
  const hostRound = await rpc(owner, "classroom_host_round", { target_session: session.id });
  assert.equal(hostRound.answer_count, 3, "Concurrent requests inflated the answer count.");
  assert.equal(hostRound.answer_counts.reduce((sum, option) => sum + option.count, 0), 3, "Chart counts disagree with saved responses.");
  console.log("PASS: simultaneous duplicate/different answers, early finish, private reveal, chart totals and ranked scores.");

  await observer.stop();
  await rpc(owner, "classroom_advance_session", { target_session: session.id, expected_revision: 2 });
  observer = await observe(guests[0], session.id, runId + "-reconnect");
  const recovered = await snapshot(guests[0], session.id);
  assert.equal(recovered.question.id, questions[1].id, "Resubscription did not recover the missed transition.");
  const q2First = await Promise.all([guests[0].rpc("classroom_submit_vote", voteArgs(questions[1])), owner.rpc("classroom_advance_session", { target_session: session.id, expected_revision: 3 })]);
  success(q2First[0], "Vote while host tried early next");
  denied(q2First[1], ["55000"], "Host early next race");
  await rpc(guests[1], "classroom_submit_vote", voteArgs(questions[1]));
  const finalRace = await Promise.all([guests[2].rpc("classroom_submit_vote", voteArgs(questions[1])), owner.rpc("classroom_advance_session", { target_session: session.id, expected_revision: 3 })]);
  success(finalRace[0], "Final vote race");
  denied(finalRace[1], ["55000", "40001"], "Host stale/early next race");
  await observer.waitFor(4);
  assert.equal((await snapshot(guests[0], session.id)).question.id, questions[1].id, "Race skipped a question.");
  await rpc(owner, "classroom_advance_session", { target_session: session.id, expected_revision: 4 });
  await observer.waitFor(5);
  console.log("PASS: provider Realtime events, resubscription snapshot recovery, and host/vote transaction races.");

  await rpc(guests[0], "classroom_submit_vote", voteArgs(questions[2]));
  const timed = await snapshot(guests[1], session.id);
  assert.equal(timed.round_closed, false, "Unanswered students did not keep the round open.");
  console.log("Checking the real 30-second deadline…");
  await new Promise((resolve) => setTimeout(resolve, Math.max(0, Date.parse(timed.session.question_deadline) - Date.parse(timed.server_now)) + 200));
  denied(await guests[1].rpc("classroom_submit_vote", voteArgs(questions[2])), ["55000"], "Late answer");
  const timeUp = await snapshot(guests[0], session.id);
  assert.equal(timeUp.close_reason, "time_up", "Deadline did not close the round.");
  await rpc(owner, "classroom_end_session", { target_session: session.id, expected_revision: 5 });
  await observer.waitFor(6);
  const ended = await snapshot(guests[0], session.id);
  assert.equal(ended.session.status, "ended", "Game did not end.");
  assert.deepEqual(ended.leaderboard, timeUp.leaderboard, "Ending changed saved final scores.");
  console.log("PASS: deadline rejection, missing-answer fallback and persisted final scores.");

  const editedPayload = { ...payload, title: payload.title + " edited", questions: payload.questions.map((question) => ({ ...question, prompt: question.prompt.replace("original", "edited"), correctIndex: 1 })) };
  const edited = await rpc(owner, "classroom_save_quiz", { quiz_payload: editedPayload, target_quiz: quiz.id, expected_version: 1 });
  assert.equal(edited.library_id, quiz.id, "Editing changed the stable library identity.");
  assert.equal(success(await owner.from("classroom_quizzes").select("id").eq("library_id", quiz.id).eq("archived", false), "Current library read").length, 1, "Editing made duplicate visible quiz entries.");
  assert.deepEqual((await snapshot(guests[0], session.id)).leaderboard, ended.leaderboard, "Quiz editing changed historical scores.");
  const ownerHistory = await appRequest(owner, `/host/history/${session.id}`);
  assert.equal(ownerHistory.status, 200, "Owner history page failed. Restart npm start with the latest build.");
  const historyHtml = await ownerHistory.text();
  assert.ok(historyHtml.includes(payload.questions[0].prompt), "Historical wording was lost.");
  assert.ok(!historyHtml.includes(editedPayload.questions[0].prompt), "History shows edited wording.");
  assert.equal((await appRequest(outsider, `/host/history/${session.id}`)).status, 404, "Another host reached session history.");
  const guestPage = await appRequest(guests[0], "/host/quizzes");
  assert.ok([303, 307, 308].includes(guestPage.status) && new URL(guestPage.headers.get("location"), APP_URL).pathname === "/login", "Anonymous token reached host pages.");
  assert.equal((await appRequest(owner, `/host/quizzes/${quiz.id}`)).status, 200, "Stable editor URL failed after an edit.");
  console.log("PASS: one editable quiz, preserved history wording/scores, owner history access and guest/outsider route denial.");

  const otherQuiz = await rpc(outsider, "classroom_save_quiz", { quiz_payload: payload, target_quiz: null, expected_version: null });
  const otherSession = await createSession(outsider, otherQuiz.id, otherQuiz.version);
  denied(await guests[0].rpc("classroom_submit_vote", { ...voteArgs(questions[0]), target_session: otherSession.id }), ["42501"], "Cross-session vote");
  await rpc(outsider, "classroom_end_session", { target_session: otherSession.id, expected_revision: 0 });
  success(await guests[0].auth.updateUser({ data: { role: "host", is_anonymous: false } }), "Editable metadata test");
  const { user } = success(await guests[0].auth.getUser(), "Authoritative guest verification");
  assert.equal(user.is_anonymous, true, "Metadata changed provider identity.");
  assert.equal(isPermanentHost(user), false, "Metadata granted host access.");
  await checkKanbanRegression(owner, outsider, guests[0]);
  denied(await guests[0].rpc("create_board", { board_name: "QA guest must not create" }), ["42501", "23503"], "Kanban guest board creation");
  console.log("PASS: cross-session/metadata denial and populated Kanban profile/board/card/movement/membership regressions; synthetic board removed.");
  console.log("PASS: final real-token/API/Realtime acceptance checks completed in classroom-test.");
  console.log("TEST ONLY: 2 QA hosts, 3 anonymous identities, 2 quizzes (plus one hidden historical revision) and 2 ended sessions remain. No production changes; no tokens/passwords were logged or saved.");
  console.log("Still requires manual mobile/keyboard, browser network interruption, and physical two-device verification. Kanban read checks supplement the earlier populated-fixture SQL regressions.");
}

try {
  await main();
} catch (error) {
  // Never print SDK objects, headers, tokens, generated passwords or full stacks.
  console.error(error instanceof Error ? error.message : "Acceptance check failed.");
  process.exitCode = 1;
} finally {
  for (const client of clients) {
    await client.removeAllChannels();
    client.realtime.disconnect();
    client.auth.stopAutoRefresh();
  }
}
