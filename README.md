# Live Classroom Poll and Quiz Tool


Current quiz workflow: edit and reuse the same library quiz for each class. Prior session content/results are preserved automatically in hidden historical revisions; hosts no longer manage copies. The implementation history below includes the older locked-copy workflow, which migration 009 supersedes.

Project 2 for Miguel Hernandez's Web Development final: a real-time classroom quiz application in development built with Codex assistance.

**Current status:** public website foundation plus host authentication are implemented. Login/registration forms, local logout, a protected /host/quizzes page and anonymous-user guards are present. The student verified live login using existing Kanban credentials, persistence after refresh, logout/protected-route behavior and continued Kanban operation. The tool environment cannot resolve external hostnames, but the student-run Terminal diagnostic reached Supabase successfully. Quiz creation/editing is now implemented locally and awaits the test-backend migration and browser verification. Student joining, voting, realtime and history are still upcoming. No migrations have been executed by Codex, provider settings changed by Codex, or deployment performed. Miguel executed the isolated baseline, compatibility migration, guest SQL test, six original Kanban regressions and real-token guest API script successfully in classroom-test. Only that test project has the compatibility change and anonymous sign-in enabled. Documentation and website foundation were committed as 75bb1e4 and 8b790ad; authentication was committed as 69f5b8f; isolated database safety has now passed student testing.

- [Development instructions and database contract](AGENTS.md)
- [Implementation plan, task cards, testing, and deployment procedure](PLAN.md)
- Local Git repository initialized; GitHub repository not created yet.
- Public classroom URL: not deployed yet.

## Intended behavior

Hosts reuse existing Supabase credentials, create persistent multiple-choice quizzes, share six-character codes, control questions, watch live bar-chart results, and review historical responses. Students join with a nickname and code without manual registration. Automatic anonymous Supabase identities enforce per-participant voting permissions. Supabase Realtime delivers updates without timed polling.

This is separate from the sibling Kanban application. The production backend will be shared, with six classroom-prefixed tables. Kanban tables and data must be preserved. Light mode is retained. The approved updated scope adds 30-second rounds, correct-answer reveal and 1,000-point scoring; speed scoring, early round closure, leaderboards and a final podium were subsequently approved; CSV, open-ended answers and word clouds remain excluded.

## Setup status and prerequisites

The project uses Next.js App Router, React, strict TypeScript, Tailwind, and copied Supabase client/config helpers from Project 1. Use Node.js 24 as specified in .nvmrc and package.json. No Supabase settings are needed to view the current public pages.

```sh
cd "/Users/miguel.hernandez/Desktop/2026- 2027 Junior Year/ITS 252/live-classroom-poll"
npm ci
npm run build
npm start
```

Open http://127.0.0.1:3001. Port 3001 avoids Project 1’s usual port 3000. For development, use npm run dev instead of build/start. Scripts use webpack because Turbopack failed under the local process/filesystem restrictions. If development reports file-watcher limits, run WATCHPACK_POLLING=true npm run dev; this watches source files only, not classroom data. Production preview uses npm run build then npm start and does not need file watching.

Checks: npm run lint, npm run typecheck, npm run build. Existing dependencies were installed offline from the matching Project 1 lockfile/cache after registry DNS failed, including on the network-access retry. package-lock.json is tracked; no node_modules or secret files are committed.

Authentication requires NEXT_PUBLIC_SUPABASE_URL and NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY. This local checkout now has those two public settings copied from Project 1 into ignored .env.local; no administrative keys were copied. For a fresh checkout, copy .env.example to .env.local and fill in the existing project URL/publishable key. Restart/rebuild after environment changes. Never commit .env.local. Host cookies use classroom-host-auth consistently in browser/server/proxy clients, isolating this application from Kanban even on the same localhost hostname. Student auth will use separate storage in its own feature. Existing hosts log in separately on the new domain. Keep the existing six-character password minimum and Confirm email OFF; no provider settings were changed.

Database setup must distinguish an existing production backend from a fresh test backend. Production already has Project 1's schema: never rerun its initial migrations or reset that database. Fresh isolated testing requires that prerequisite schema plus synthetic records. The isolated preparation procedure is now in supabase/test-setup/README.md. The first file is test-setup/01_kanban_baseline.sql; the compatibility migration is migrations/202612170001_anonymous_auth_compatibility.sql. SQL execution has not been verified yet.

The existing Auth profile trigger rejects users without email. A reviewed migration must safely bypass Kanban profile creation for anonymous identities before enabling anonymous sign-ins. Existing permanent profiles must continue to synchronize. See PLAN.md for isolated verification, backup, deployment and recovery steps.

## Proposed database schema

| Table | Purpose / relationships |
| --- | --- |
| classroom_quizzes | Owned by an existing public.users host; title, version and content-lock timestamp |
| classroom_questions | Ordered question prompts belonging to a quiz |
| classroom_answer_choices | Ordered labels belonging to a question |
| classroom_sessions | Quiz lobby/live/ended state, unique code, current question and revision |
| classroom_participants | Session membership linked to anonymous Auth identity and nickname |
| classroom_responses | One participant/question response referencing a valid choice in that session's quiz |

All tables use UUID primary keys. Composite foreign keys prevent cross-session/question/choice submissions. Unique constraints prevent duplicate responses, repeated identity/nickname within session, repeated positions, and code collisions. RLS limits hosts to owned data and students to their joined session/current question/own responses. Writes use authorized transactional RPCs. Full fields, constraints, limits and permission rules are in AGENTS.md.

Quizzes become immutable when first hosted; an editable copy supports later changes. This preserves history without extra snapshot tables. No deletion UI or automated retention cleanup is planned.

## Validation evidence

Documentation checks passed for the original three documents, six schema entities, 16 task cards and links. Website lint and TypeScript checks passed. The production webpack build passed, prerendering /, /login, /join and the not-found page. HTTP checks verified 200 responses, expected page content, served CSS including mobile rules, and a 404 response for an unknown route. These checks ran on Node.js 25.2.1 because Node 24 was not installed; a Node 24 run remains pending. Browser automation reported no connected browsers, so visual desktop/mobile and keyboard checks remain pending. No application unit tests were added for this static foundation. At the foundation stage, SQL and ordinary-token checks were pending; later isolated SQL/guest-token results are recorded below. Physical-device realtime testing is still pending. PLAN.md specifies the testing order and exact two-device scenario. Do not interpret planned checklists as completed verification.

## Contributions

### Codex

- Inspected Project 1 source/configuration/instructions/migrations/tests read-only.
- Drafted the implementation plan and architecture following the student's requirements.
- Created README, AGENTS.md and PLAN.md; initialized the separate local repository and committed reviewed documentation.
- Implemented the public website foundation and shared branding/entry components, adapted framework configuration, and copied reusable Supabase config/browser/server helpers from Project 1.
- Installed dependencies and ran lint, typecheck, production build and HTTP checks.
- Implemented host authentication by adapting Project 1 validation, forms, logout and proxy code; added permanent-host guards, isolated host cookies, protected host layout and an empty quiz-space page.
- Added three host-access unit tests alongside six reused validation tests and a read-only Supabase diagnostic.
- Prepared an atomic empty-project Kanban prerequisite baseline, a narrowly scoped anonymous-profile compatibility migration, a new SQL isolation regression and copied original regressions with source hashes. Static preservation checks passed; no remote SQL execution occurred.
- Has not implemented quizzes, session logic, realtime or deployment.

### Miguel Hernandez

- Supplied project requirements and preservation constraints.
- Selected a separate application/repository and automatic anonymous student identities.
- Approved beginning implementation of the plan.
- Will manually track Project 2 progress using the existing Kanban board.
- Ran the Supabase diagnostic successfully in their own Terminal (Auth settings/health both HTTP 200), started the website, and reported successful existing-account login, refresh persistence, logout/protected-route behavior and continued Kanban operation.
- No independently edited Project 2 source changes have been reported.

Update this record after each feature: identify authored code, student source edits, decisions, setup actions and test evidence separately. Do not attribute assisted source code as independent student work or claim unperformed tests.

### Work log

| Date | Work | Evidence / status |
| --- | --- | --- |
| 2026-12-17 | Documentation stage | Approved; committed as 75bb1e4. |
| 2026-12-17 | Website foundation | Approved for next feature; committed as 8b790ad. Student screenshots show host/student entry pages render on desktop. Mobile/keyboard and Node 24 checks pending. |
| 2026-12-17 | Host authentication | Nine tests, lint, typecheck, webpack build, route/redirect/no-store checks and invalid multipart-form submissions pass. Tool-run connection check failed with ENOTFOUND. Student-run Terminal diagnostic returned HTTP 200 for Auth settings and health; student reported live login, refresh persistence, logout/protection and Kanban regression checks passed. Feature accepted. Registration, explicit expiry and anonymous-token integration checks pending. |

## Website files explained

- src/app/page.tsx: homepage and clearly labeled illustrative answer totals, with no database reads.
- src/app/globals.css: shared palette, spacing, responsive layouts, focus/skip-link and reduced-motion styles.
- src/app/layout.tsx: shared document structure, metadata and skip link.
- src/components/classroom/brand.tsx: reusable home link and navigation.
- src/components/classroom/entry-preview.tsx: unavailable student entry state until session joining is implemented.
- src/app/login/page.tsx and src/app/register/page.tsx: host forms; verified permanent hosts redirect to /host/quizzes.
- src/app/join/page.tsx: student joining remains unavailable.
- src/app/not-found.tsx: accessible recovery for unknown routes.
- src/lib/supabase: typed client creation, public-key validation, isolated host cookie options, request-scoped getHost/requireHost verification, and cookie refresh proxy.
- src/types/database.ts: existing shared profile shape; classroom tables will be added with migrations.

The sample chart is illustrative only. No active session, participant count or persisted answer is implied.

## Host authentication walkthrough and acceptance

1. Open http://127.0.0.1:3001/login and use the same email/password as Kanban. Do not share your password in chat.
2. Successful login should open /host/quizzes and display your signed-in email. This page intentionally has no quiz-creation action yet.
3. Reload to verify session persistence; opening /login while signed in should return to the host page.
4. Log out; /host/quizzes should redirect to /login. Kanban should remain signed in if it was already open.
5. Verify wrong-password handling, registration mismatch/short-password validation, and keyboard/mobile use. Only create a new host account if needed; account creation writes an Auth identity and profile to the shared backend.

Local logout uses Supabase scope local: it ends this classroom session without signing out other sessions. There is no authentication bypass or guest host mode. The host guard checks a provider-verified user with a nonempty ID/email and is_anonymous=false; user metadata cannot grant access. Every future protected mutation must independently call requireHost, regardless of layout protection.

Files/functions: src/actions/auth.ts validates input, invokes provider password auth, handles expected failures and redirects outside catch blocks. src/components/auth/auth-form.tsx uses React action state for pending/error feedback without returning passwords. src/lib/validation/auth.ts is reused validation; src/lib/validation/host.ts checks permanent identity. require-host.ts verifies the user on the server once per render. src/proxy.ts covers login/register/host routes; its helper refreshes cookies and marks responses private/no-store. The protected host layout and page both require a host. logout-button.tsx reports sign-out failures rather than pretending logout succeeded.

Run npm run test:auth and npm run check:supabase alongside lint/typecheck/build. The diagnostic reads public configuration and checks provider settings/health without creating accounts or printing keys. In the current tool environment it fails with ENOTFOUND, even with network access requested. If sign-in cannot reach Supabase, try the diagnostic and run the website from your own Terminal; verify project status/URL and network DNS before changing any authentication settings. The student subsequently verified existing-account login, persistence after refresh, logout/protected-route behavior and Kanban operation using their own Terminal server. Live registration, expired-token recovery and anonymous-JWT integration rejection remain unverified. No host accounts were created automatically for auth testing; the later guest API test created one anonymous identity only in classroom-test.

## Isolated database preparation status

The student's screenshot confirms a healthy separate classroom-test project, reference cgwzwbcpkzszvgxjsajj. The existing app still points at the original backend; .env.local was not changed for testing. See [test-only SQL instructions](supabase/test-setup/README.md) for the guarded baseline, compatibility migration and regression run order.

Codex statically checked all six baseline migration bodies against Project 1, verified their hashes and six unchanged copied regression bodies, confirmed one outer baseline transaction/early empty-project guard, and compared the compatibility function to the original: only the anonymous-identity early return changes. These are source checks, not PostgreSQL execution. All isolated compatibility/Kanban SQL checks and the real-token guest API check now pass, based on Miguel’s results. Backup and shared production changes remain pending. The authentication commit is 69f5b8f; the database-safety feature is accepted for its commit.

### Isolated SQL results reported by the student

- classroom-test baseline: PASS; empty Kanban prerequisite structure installed.
- Anonymous Auth compatibility migration: PASS.
- Guest isolation/permanent profile compatibility regression: PASS; temporary fixtures rolled back.
- Six original Kanban regressions: all PASS, reported by Miguel with SQL Editor screenshots (security, boards, columns, cards, ordering, membership).
- Provider-issued anonymous-token/API checks: PASS, full output provided by Miguel after running npm run test:guest-api in his Terminal.

These results were reported by Miguel from Supabase SQL Editor. Codex has not executed remote SQL. The original production project and app environment remain unchanged by this stage.

### Real-token test preparation

Added npm run test:guest-api. This is a manual integration check, not part of the offline unit suite. First enable anonymous sign-in only in classroom-test; then run from the project directory in your own Terminal and enter that project's sb_publishable_ key when prompted. No secret key, account password or environment-file change is needed. The script hardcodes the confirmed test URL and never loads .env.local. A wrong project's key should fail provider authorization against that fixed URL.

It creates one real anonymous test identity (which remains in the test project's Auth users), keeps tokens only in memory, verifies anonymous identity and the permanent-host predicate, checks no visible Kanban rows and denied profile/board creation, updates user-editable metadata and repeats the access checks. Each run creates another anonymous identity; do not run repeatedly after a failure without reviewing its message. Empty-row API checks supplement rather than replace the populated-fixture SQL checks. The host guard predicate is exercised with a provider-verified identity; a complete anonymous-JWT browser route test remains separate. Miguel subsequently provided all four PASS messages from a real run. One anonymous test identity remains; production configuration/data was not used or changed.

### Database-safety acceptance

Miguel supplied all PASS lines for real anonymous sign-in/provider verification, rejection by the application host predicate, denied Kanban reads/profile/board creation, and metadata escalation rejection. Together with the seven SQL regression files (guest compatibility plus six original Kanban tests), this completes the isolated database-safety feature. Anonymous sign-in is enabled only in classroom-test. Codex prepared the files and local checks; Miguel ran the SQL/API checks and configured the test project. No independent student source edits were reported. End-to-end anonymous-token browser-route and expiry checks remain future acceptance work.

## Classroom schema/security stage in progress

The database-safety feature was committed as 98f25c8. The next migration, supabase/migrations/202612170002_classroom_schema_and_security.sql, is prepared for classroom-test only at this stage. It creates quizzes/questions/choices/sessions/participants/responses with database duplicate-vote prevention, same-session/quiz/question/choice relationships, unique join codes and participant identities/nicknames, and six RLS read policies. Five private definer helpers verify permanent quiz ownership, session ownership/membership, own participation and current-question visibility without recursive policies. Their execution grants are explicit. All direct table writes are revoked; transactional host/student write RPCs are added with their later feature stages.

Schema-specific types are in src/types/database.ts. The migration does not change Kanban tables/functions/policies, enable realtime publication, change environment values or add quiz/session UI behavior. Host controls, quiz locks/count completeness checks and voting transactions remain upcoming. The rollback-only test supabase/tests/classroom_schema_security.sql covers owner A/B isolation, joined/unjoined anonymous students, future-question denial, raw-write denial, duplicate voting, cross-record FK attacks, nickname/identity/code uniqueness, ended state and preservation of responses when a test Auth identity is removed.

Codex ran source checks confirming six tables/RLS policies, five helpers, transaction boundaries and no existing-table alterations, plus lint/typecheck and nine auth tests. SQL engine execution of these NEW files is pending; the previous safety/compatibility files already passed student-run testing. Do not rerun the initial baseline.

### Classroom schema acceptance

Miguel supplied PASS screenshots for 202612170002_classroom_schema_and_security.sql and classroom_schema_security.sql in classroom-test. The six tables, constraints, owner/student boundaries and history preservation SQL checks passed; synthetic fixtures rolled back. These are student-executed results. Local lint/typecheck/build and nine auth tests also passed. No classroom schema is installed on the original production backend yet.

## Quiz management: implemented, verification in progress

Classroom schema/security was accepted after Miguel’s SQL Editor PASS screenshots and committed as 06520e2. The next feature implements /host/quizzes (owned library), /host/quizzes/new and /host/quizzes/[quizId]. Hosts can create/save/reopen drafts, add/edit/remove questions and choices, and move questions up/down. Supplied text must be nonblank and within the documented limits; drafts can have no questions or fewer than two choices. Hosting completeness is enforced in the upcoming session feature. There are no scoring/correct-answer features.

Database setup in classroom-test: run supabase/migrations/202612170003_quiz_management.sql, then supabase/tests/quiz_management.sql as separate complete queries. The migration adds only the explicitly authorized classroom_save_quiz function. The test covers draft creation/normalization, ordered persistence, atomic replacement, version conflicts, invalid input/counts, owner isolation, anonymous/logged-out denial and locked content. These new SQL files have not been executed yet; all tests roll back their synthetic fixtures.

Major files/functions:

- src/lib/validation/classroom.ts: validates unknown payloads/IDs/versions, normalizes plain text and keeps draft incompleteness distinct from invalid supplied text.
- src/actions/classroom/quizzes.ts: independently verifies host, validates submitted form, calls the RPC, preserves unsaved input on expected errors and refreshes/redirects after success.
- src/lib/classroom/queries.ts: reads the host’s library and ordered quiz content under RLS; unrelated or invalid quiz URLs produce 404.
- src/components/classroom/quiz-editor.tsx: controlled local draft inputs, stable question keys/reordering, question/choice controls, pending state and explicit saves. Local keys are never trusted as database IDs. Draft questions are atomically replaced on save until locked; historical IDs are preserved once hosting begins.
- The SQL save function validates again and locks the quiz row, refusing stale versions or hosted content before replacing ordered draft rows. Updated_at/version change with a successful save. All raw table writes remain revoked.

Quiz lint/typecheck/production build passed on Node 25.2.1 along with six new quiz tests and nine existing auth tests. No browser quiz save/persistence/security test is claimed yet. Run npm run test:quizzes and npm run test:auth for the unit suites. Tool DNS limitations remain, so live checks run from the student’s own Terminal.

### Local test-backend switch (not performed yet)

The app still points to the original backend, which does not yet have classroom tables/RPCs. Complete the classroom-test SQL checks before testing the new UI. Then stop the local website server and explicitly run npm run use:test-backend. It prompts for the TEST sb_publishable_ key, verifies it against the fixed classroom-test Auth endpoint, preserves the original ignored .env.local as ignored .env.original-backend.local and replaces only the two public Supabase values. It does not change either remote database or the Kanban application. Rebuild with npm run build and restart with npm start. Neither this helper nor its environment switch has been run by Codex.

For test-host registration, set Confirm email OFF only in classroom-test to match the existing no-email-verification workflow. Register a test host on the classroom website after switching; original accounts/passwords are not copied to a separate Supabase project. Existing Kanban users remain in the original backend. Later, restore the saved environment file and rebuild only after the reviewed classroom migrations are installed on the original backend with backup safeguards.

### Quiz browser acceptance (pending)

Create a quiz with two questions/two choices each; save, reload and reopen from the library. Change order/text/choices and confirm persistence. Save a title-only draft. In two tabs, save an edit in one, then attempt a stale save in the other: it must report a conflict while keeping local input. With a second test host/browser, try opening the first host’s quiz URL: 404. Check keyboard/mobile controls and logged-out access. Record actual results before marking the feature complete or committing it.

Codex authored this feature and its tests/configuration helper. Miguel has not yet reported quiz UI/API checks or independent source edits. No new dependencies were installed.

### Quiz management accepted verification

Miguel reported PASS for quiz migration/rollback-only SQL regression and then confirmed browser saving, refresh persistence and editing/save/refresh. He ran the explicit local test-backend switch, rebuilt/restarted, turned Confirm email OFF in classroom-test and registered a test host; original shared project accounts are unchanged. These are student-run checks. Local lint/typecheck/build and 15 unit tests passed earlier. The feature is accepted for commit; remaining cross-host URL, multi-tab UI conflict, mobile/keyboard checks stay in final acceptance. Codex did not independently execute these live checks.

## Host session controls: implemented, verification pending

Quiz management is accepted and committed as 7d229f7 after Miguel's SQL and browser save/edit/refresh results. Host session lifecycle is now implemented locally. A complete saved quiz can create a lobby with a six-character code, resume its active session, start the first question, advance forward and end. State persists in PostgreSQL. Hosting freezes quiz content; Make editable copy produces fresh draft/question/choice IDs while keeping historical content. Another session can host the same locked quiz once the earlier session ends. No existing production tables or data are changed.

Files/functions:

- 202612170004_session_lifecycle.sql: public create/start/advance/end/copy functions and a private transition helper. Definer functions fix search_path, authorize ownership and restrict execution. Create/copy take the quiz lock; controls take the session lock and compare revision. The later vote function must share that lock. Completeness is checked again in PostgreSQL.
- src/actions/classroom/sessions.ts: server-verified host actions, safe error feedback, expected-version/revision handling and up to five cryptographic code-collision retries. Redirects occur outside catch blocks. Repeated creation resumes an existing active session.
- src/lib/classroom/join-code.ts: Node crypto.randomInt sampling over the documented unambiguous alphabet. Database uniqueness is authoritative.
- src/lib/validation/sessions.ts: validates IDs, integer revisions/versions and only start/next/end intents; end also requires explicit form confirmation in the action.
- src/components/classroom/host-session.tsx: lobby creation/resume/copy forms and start/next/end controls, with pending/error states. The quiz editor prevents hosting unsaved or incomplete content.
- src/app/host/sessions/[sessionId]/page.tsx and loadHostSession: authorized persisted session/question display. Other hosts receive 404. Lobby/active/ended screens are distinct.

The extra TypeScript allowImportingTsExtensions setting supports shared validators in the native Node test runner; noEmit remains enabled. Local checks passed: lint/typecheck and 19 unit tests. Tests validate revision zero vs quiz version one, malformed IDs/files/revisions, allowed controls and code format. SQL regression covers incomplete/stale quiz hosting, code collision, single active session/retry, locking, start/question order, stale controls, final-question boundary, ended-state preservation, copy editing, outsider/guest/logged-out denial and private helper restriction. A full concurrent-client race test is still pending.

### One-run test setup

Use only classroom-test. Copy supabase/test-setup/02_install_and_test_sessions.sql into a new SQL query and run it in full. This bundle installs the feature and executes its regression after a savepoint, then rolls back ONLY test fixtures and commits the functions. Expected final result: PASS: session controls installed and tested; all test fixtures rolled back. A failure must be reported; do not remove checks. Do not run the standalone migration again after a successful bundle. Source files remain supabase/migrations/202612170004_session_lifecycle.sql and supabase/tests/session_lifecycle.sql.

The bundle has been source-checked but has not been executed against PostgreSQL yet. After its PASS, stop the older local server with Control+C, then npm start using the latest built files. Open a complete saved quiz, create a lobby, verify the six-character code, start, advance and end. Reload to confirm persistence; return to quiz and verify content is locked but its editable copy can be saved. Student joining and realtime delivery are future stages, so this acceptance is for host controls only. Do not stop/restart the server through the tool environment: its DNS cannot reach Supabase; use your own Terminal as before.

Miguel explicitly switched local configuration to classroom-test and saved Confirm email OFF for host registration; original settings are backed up in ignored .env.original-backend.local. Codex has not executed a production migration or a remote host-session test. No test account password or private key is requested/logged.

### Student joining (implementation pending test-project review)

`/join` now accepts a six-character code and nickname. `src/components/classroom/student-join.tsx` performs admission and restores a saved membership after refresh; `src/lib/supabase/student.ts` isolates anonymous browser authentication from host cookies. `src/lib/validation/student.ts` normalizes inputs. Migration `202612170005_student_join.sql` adds the session-locked, caller-derived admission RPC; only authenticated anonymous identities can call it successfully. Existing memberships resume without creating another participant or changing their nickname. Closed sessions deny new admission.

For classroom-test, run the entire `supabase/test-setup/03_install_and_test_student_join.sql` bundle once, then restart the built app. Expected result: `PASS: student joining installed and tested; all test fixtures rolled back.` This combines the new migration and rollback-only `supabase/tests/student_join.sql`; do not also install the standalone migration. Use Chrome for the host and Safari at `/join` for the student; join an active code, refresh and verify the same nickname. Real question answering/live updates are subsequent stages. Remote admission tests and Safari results are not yet claimed.

Student admission review: Miguel supplied SQL bundle PASS and Safari screenshot showing Kirk joined RW5Y46 while Chrome remained the host. Refresh preservation was not independently confirmed. He identified that live questions and updates are missing and explicitly requested that working behavior; combining cards 9 and 10 student delivery in the next feature under his instruction.

### Student live questions and voting (pending test-project review)

`src/components/classroom/student-live.tsx` renders the live question and saved-answer confirmation, subscribes to session/own-response changes, resynchronizes after reconnect and pauses answering while disconnected. `src/lib/classroom/student-sync.ts` prevents stale snapshot results replacing newer state. Migration 006 provides an atomic authorized snapshot, session-locked voting RPC and classroom-only Realtime publication additions. Same-answer retries are idempotent, changed answers are denied, and new votes require the live current question. This stage originally had no timer; the approved timed-game update below adds local countdown display and a single expiry snapshot, with no recurring network polling.

After join setup passes, run `supabase/test-setup/04_install_and_test_student_live.sql` in classroom-test; expect `PASS: live questions, voting and realtime installed and tested; all test fixtures rolled back.` Restart the app and load the updated Safari page once. Thereafter start/next/end in Chrome should update Safari automatically; submit an answer, check confirmation and persistence, then interrupt/reconnect the network and verify recovery. These remote browser/concurrency checks remain pending. Local automated checks cover 26 validation/synchronization/auth cases. Supabase integration follows https://supabase.com/docs/guides/realtime/postgres-changes and installed realtime-js replication-readiness options.

### Timed quizzes and points (new approved scope; pending remote review)

Hosts mark one correct choice per question. New sessions give the class a shared 30-second round, then reveal the correct answer automatically. A correct on-time answer earns 1,000 points; wrong/missing answers earn zero. Students see their own cumulative score. Host Next question and End session unlock after the round expires, enforced independently by PostgreSQL. Refreshing or joining late uses the remaining time and preserves saved responses/points. No speed bonus or leaderboard is included.

`202612170007_timed_scoring.sql` adds two private tables: `classroom_answer_keys` (question and same-question correct choice), `classroom_rounds` (session/question start, 30-second deadline, point policy). They have RLS, no client table grants and no Realtime publication. Six public classroom tables remain. Existing sessions stay untimed. To use an old hosted quiz, Make editable copy, mark each correct choice and save, then create a new session. No old answers/scores are invented. Scores are derived without duplicate awards from persisted on-time responses and frozen round/key records.

`use-round-clock.ts` uses the server clock and local monotonic elapsed time for display; only one snapshot request is scheduled at expiry. Student snapshots hide the key and current-round points before deadline. `HostSessionControls` retrieves the owner's round state and unlocks host controls after server-confirmed expiry. Database votes reject late acceptance even if the browser clock/UI is altered. The quiz editor and validation carry an optional zero-based correctIndex in drafts; hosting requires a valid one. Copying preserves the correct choice using fresh question/choice IDs.

Run all of `supabase/test-setup/05_install_and_test_timed_rounds.sql` in classroom-test. Expected: `PASS: 30-second rounds, correct answers and points installed and tested; all test fixtures rolled back.` Then restart the built app, reload Chrome/Safari to load the new code, copy/edit an existing quiz and run a fresh session. Verify timer, blocked early Next, on-time submission, automatic reveal, +1,000 for correct/zero for wrong, next-round reset and final score persistence. Remote SQL and timed browser checks remain pending; original production is unchanged.

### Speed points, all-answered finish and podium (approved; pending test-project review)

New sessions use decreasing points for correct responses: `round(1000 * (1 - elapsed_seconds / 60))`, clamped to 500–1,000 within 30 seconds. For example, an immediate answer earns 1,000, 15 seconds earns 750, and an answer just before deadline earns 500. Wrong/unanswered responses earn zero. Server acceptance time decides both eligibility and score. Original flat-policy sessions keep their original results. Reusing the same saved quiz for a new session enables speed mode without another quiz copy.

Rounds now end as soon as every joined participant has answered, or at 30 seconds if anyone is missing. Joined participants include temporarily disconnected students. A zero-participant round does not immediately finish. The last accepted vote persists early closure and increments session revision, so all authorized screens update via Realtime. A later join cannot reopen it; that student can watch results and play the next round. Next/End are unlocked only after confirmed closure.

Hosts see live joined/answered counts. After a round, host and students see ranked nickname/score totals (highest first). Ties use cumulative correct-answer time, then join order/ID. Individual answers and Auth identities stay private; leaderboard snapshots are authorized for the owner/joined participants only, and unfinished-round scores/keys remain hidden. `leaderboard.tsx` presents the list and final available podium places in third → second → first order, two seconds apart. At game end the full ranking appears after the reveal; Show all results can skip it. Refresh/reconnect uses the persisted ended_at and server time to resume presentation. No recurring network polling is introduced.

Migration 008 adds private round scoring policy/closure fields and public session policy/closure metadata, then replaces the locked voting/transition functions and authorized snapshots. `private.classroom_rankings` and `private.classroom_response_points` expose no direct client grants. Existing raw RLS is preserved. Local `podium.ts` tests cover reveal order and fewer than three players. SQL regression validates speed values, early finish, late/duplicate denial, privacy and score ordering using controlled synthetic clock fixtures.

Run `supabase/test-setup/06_install_and_test_speed_leaderboard.sql` once in classroom-test. Expected: `PASS: speed points, early finish and leaderboards installed and tested; all test fixtures rolled back.` Restart the built app and reload Chrome/Safari once to load new client code, then create a fresh session from a saved quiz with correct answers. For full third/second/first verification, join with at least three isolated student browsers/profiles before starting. Answer at different speeds, verify early finish and ordered points, advance, then End session to watch the podium. Database/ordinary-token browser and genuine concurrency results remain pending. All 31 local tests/lint/typecheck pass; prior stage SQL results do not prove these new rules.

### Single-click student answers

Clicking/tapping an answer now submits immediately. Choice buttons support keyboard Enter/Space, lock on the first click and show saving/saved feedback while the class finishes. Normal play has no separate Submit button. A network failure can retry the original choice; refresh/reconnect restores the existing database response. Database voting, deadline, speed score and all-answered rules remain unchanged. This UI update only needs the app restarted/reloaded; there is no new database installation. Browser verification remains pending.

### One editable reusable quiz (pending test-project review)

Open Edit quiz, change questions/choices/correct answers, Save changes and Create live session for the next class. The host keeps one library entry and stable editor link. Editing a quiz used by a past/live session automatically preserves its historical revision while saving the next-class content. Current sessions keep their original questions/answers/scores. Unhosted drafts save in place. Existing separate quizzes/copies are kept separate; nothing is silently merged or deleted.

Migration `202612170009_reusable_quiz_library.sql` adds `library_id` (stable self-referencing root), `archived`, and a partial unique index for the current revision. Save/create serialize on the stable root then current revision; ID/version checks prevent stale-tab overwrites. Creating a session resumes any existing active game across that library's revisions. Question/session/response/answer-key relationships of archived revisions remain untouched. `queries.ts` resolves editor links to current content and session pages to exact historical content. Save action updates the client’s current revision ID after automatic archival so repeated saves and hosting work in the same editor.

Run all of `supabase/test-setup/07_install_and_test_reusable_quizzes.sql` in classroom-test. Expected: `PASS: editable reusable quizzes installed and tested; all test fixtures rolled back.` Restart the built website, reload Chrome, open the existing quiz and edit/save it directly. Refresh and confirm edits, verify only one current library card for that quiz, then host a new session. Historical session wording/key/points should remain unchanged. Local lint/typecheck/production build pass; new remote SQL and browser/concurrent-save checks remain pending. No shared production or original Kanban changes occurred.

Miguel supplied the reusable-library test-project SQL PASS and approved the current changes. Core play and editing features are accepted. Live answer-count bars, session-history browsing, final multi-client/mobile/security/regression checks, production deployment and final documentation remain. Approval does not establish pending scenarios as tested.

### Host live answer-count charts (pending test-project review)

The host's active question now has Class answers bars showing every choice and its count, including zeros. Counts update via existing response subscriptions and reset per question/session. They use response totals from the authorized host snapshot; events trigger snapshot replacement rather than local count increments. HostAnswerChart labels choices/counts as text and treats the graphical tracks as decorative, with responsive widths and freshness feedback.

Migration 010 only adds answer_counts to classroom_host_round, retaining its existing authorization, leaderboard and other fields. Student voting, speed points, all-answered closure, podium, reusable editing and prior game functions are unchanged. Protected UI/action files were hash-checked. SQL regression covers ordered/zero counts, duplicate retry, final 2/1/0 totals, question/new-session isolation and host-only access. Existing 31 local tests, lint/typecheck pass; remote SQL and live browser chart checks remain pending.

Run all of `supabase/test-setup/08_install_and_test_host_charts.sql` once in classroom-test. Expected: `PASS: host answer charts installed and tested; all test fixtures rolled back.` Restart the built website and reload the host screen. Start a question and submit answers in Safari; verify Chrome's bars/counts update without refreshing while leaderboard/scoring continue as before. The database change adds read-only snapshot data; it does not change game records/rules.

### Saved session history (pending browser review)

Hosts now have a Session history link. It lists completed games by original quiz title, code and end time; View results opens final leaderboard/scores, saved answer-count charts and expandable individual answers per question. Missing answers are separate from questions never presented. Legacy unscored games/questions are labeled honestly. Edit or host this quiz again returns to the same stable library entry, while history always reads its original archived revision. Dates are labeled UTC.

`src/lib/classroom/history.ts` performs permanent-host/ownership checks and existing RLS-authorized reads. `history-data.ts` handles paginated records and saved answer summaries. Reads continue until an empty page, so sessions with more than 1,000 responses are not silently truncated. List pagination is 25 completed sessions per page. Game controls, scoring, leaderboard, podium, student voting and quiz editing remain unchanged; no new migration/RPC is required.

Local lint/typecheck and 36 tests pass, including five history aggregation/pagination tests. Production webpack build passed for both history routes; browser review remains pending. Restart the built website, reload Chrome, click Session history and View results on an ended game; expand a question and compare its saved answers/scores to the game. Try an old game after editing its quiz and verify original wording remains. Direct outsider-ID and mobile/keyboard checks remain final acceptance work.

### Final real-token acceptance command (prepared; live run pending)

Keep the latest built app running with npm start in one Terminal tab, then run `npm run test:acceptance` in another tab in this project. The script is hard-coded to classroom-test and rejects local configuration pointing elsewhere. It reads only the local public URL/key; no key paste or service-role key is required. Preflight requires Confirm email OFF and the local app responding. It takes about 1–2 minutes, including a real 30-second deadline wait.

It creates two QA hosts, three anonymous test identities, two quizzes and two sessions in the isolated test project; these records remain. Generated passwords/tokens stay in memory and are not logged/saved. Tests cover normal JWT/RLS/route authorization, duplicate/different-answer races, host/vote races, early close and timeout, real provider Realtime events/resubscription, charts, rankings, editable library/history preservation and metadata escalation. It also creates a synthetic Kanban board/card and exercises permanent profile/membership/column/card/movement behavior and guest isolation, then deletes only that newly created board through its owner RPC. It never contacts or mutates the production backend.

Expected final result: `PASS: final real-token/API/Realtime acceptance checks completed in classroom-test.` Run `node scripts/test-acceptance.mjs --check-config` for the local no-network/no-mutation guard check only. The full script has not yet been run remotely; prepared test code is not evidence of passing integration. Local syntax/config-only/lint/typecheck and 36 tests passed. Browser automation currently has no connected browsers. Manual mobile/keyboard, actual browser network interruption, Node 24 and public two-device checks remain separate.

### Full integration acceptance result

On 2026-12-17 Miguel supplied the complete PASS output of npm run test:acceptance, covering all real-token permissions, concurrent-answer/host races, provider Realtime recovery, live deadline/score behavior, preserved editable-library/history/route authorization and populated test Kanban regressions. The synthetic Kanban board was removed; the documented QA identities/game fixtures remain in classroom-test. No production change or secret logging occurred. This is student-run evidence. Manual browser layout/keyboard/network interruption, Node 24, public deployment and physical-device acceptance are still pending.

### Publication preparation

Miguel reported the narrow-browser, keyboard answer and Wi-Fi reconnect checks complete. Separate GitHub/Vercel publication is next; physical phone/two-device acceptance is still pending. See DEPLOYMENT.md for exact remaining steps, backup boundary and deployment environments. Node 24 CI, .nvmrc, vercel.json and .vercelignore are prepared. No remote repository/public URL or production migration is claimed. Source credentials scan passed; only placeholder .env.example is tracked.
