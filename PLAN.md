# Project 2 implementation plan

Status: core classroom game, reusable quiz editing, live charts and session history accepted. Isolated SQL and full real-token/Realtime/concurrency/Kanban regressions passed in Miguel’s Terminal. Narrow-screen, keyboard and Wi-Fi recovery reported working. Current step: separate GitHub/Vercel publication; Node 24 CI, production backup/shared migration, public deployment, physical two-device test and final handoff remain.

## Baseline and architecture

Project 1 was inspected read-only: Next.js App Router, React, strict TypeScript, Tailwind, Node.js 24, typed Supabase browser/server clients, server actions, transactional RPC writes, RLS reads, GitHub/Vercel. Its five tables are users, boards, board_members, columns, cards. No dark mode, realtime implementation, or chart library exists. Working tree was clean at inspection. Live database settings were not inspected.

Use this sibling directory as a separate repository/site, sharing the existing production Supabase project and registered host accounts. Reuse selected auth/client/style code with attribution. Host pages use server-verified permanent identity and server actions; students use a separate browser-only anonymous client and authorized RPCs. Supabase Realtime updates questions and host counts. See AGENTS.md for the full six-table schema, limits, permissions, and transaction invariants.

The existing Auth profile trigger rejects null email. A narrowly scoped compatibility migration must skip anonymous identities and preserve email-user synchronization. This is a shared-backend change despite separate deployments; protect it with regression tests and backup. No existing Kanban table/policy changes are planned.

## Public interfaces and organization

Routes: /login, /register, /host/quizzes, /host/quizzes/new, /host/quizzes/[quizId], /host/sessions/[sessionId], /host/history, /host/history/[sessionId], /join, /play/[sessionId]. Root offers host login and student join. Host pages reject anonymous users. Public student shells restore identity on the client and never cache private records across users.

Database RPCs (all prefixed classroom_): save_quiz, copy_quiz, create_session, start_session, advance_session, end_session, join_session, submit_response. Save uses expected version; controls use expected revision. Return typed success data and clear expected validation/conflict errors. No caller supplies authoritative host/student identity.

Proposed folders:

```text
src/app/                       route pages, layouts, global styles
src/actions/classroom/         host quiz and session server actions
src/components/auth/           adapted existing host authentication UI
src/components/classroom/      editor, host/student session, join form, bars, connection status
src/lib/supabase/               copied/adapted clients, separate student client, require-host, proxy
src/lib/classroom/              authorized queries, student RPC wrappers, realtime hook, aggregation
src/lib/validation/             classroom validation shared by UI/actions
src/types/database.ts          schema and RPC types maintained with migrations
src/proxy.ts                   host session refresh coverage
supabase/migrations/           ordered new migrations only
supabase/tests/                transactional integrity and permissions tests
tests/                         validation, aggregation, reconciliation tests
```

The editor owns draft inputs and explicit saves. Host session owns controls and presentation; student session owns waiting/voting/confirmation states. The realtime hook owns subscriptions and reconciliation; aggregation produces counts from unique response records; results chart renders bars and a text/table equivalent. Keep database authorization in SQL, not only components.

## Workflows and design

Host: login with existing credentials -> create/save quiz -> create lobby -> share code -> see participants -> start first question -> observe live counts -> next -> end -> review historical totals and individual nickname responses. Session content is immutable; the library stays editable with automatic hidden historical revisions. Closing the browser does not end the persistent session.

Student: enter code/nickname -> restore/create anonymous identity -> join lobby/current question -> select and submit once -> confirmed feedback -> automatically receive next question -> ended screen. Same browser restores participation and vote. Unknown/ended code and duplicate nickname show clear errors. No future questions or aggregate results are exposed to students.

Use Project 1 indigo/slate light styling, distinct host/student layouts, prominent code/question text, at least 48-pixel answer controls, keyboard focus, pending/error/confirmed states, and horizontal labeled bars with numeric counts. Stack desktop host controls/results on mobile. Zero votes must render safely. No new chart dependency, dark-mode system, or optional features.

## Ordered Kanban cards

Each row is one manual task card. Completion requires its checks, student review, and then its commit. A checkbox indicates accepted completion, not merely file creation.

| Done | Card title and description | Completion criteria | Commit after review |
| --- | --- | --- | --- |
| [x] | 1. Document requirements and safeguards: record architecture/schema/rules | AGENTS, PLAN, README reviewed; optional scope excluded; Project 1 untouched | docs: define classroom requirements and architecture |
| [x] | 2. Create separate application foundation: reuse framework/client/config | Independent app runs; Node 24/checks configured; no Kanban features or secrets copied | chore: establish classroom application |
| [x] | 3. Verify host authentication: adapt branding/redirects/protection | Existing credentials, logout, and permanent-host guards work | feat: reuse host authentication |
| [x] | 4. Prepare database safety and guest compatibility: isolated baseline and trigger exception | Anonymous identity succeeds without Kanban profile; permanent profiles and existing SQL regressions pass | fix: support classroom guest identities safely |
| [x] | 5. Add classroom schema and permissions: six tables, constraints, RLS/RPC boundaries | Ownership, outsider, guest, direct-write denial and FK tests pass; five old tables intact | feat: add classroom database security |
| [x] | 6. Build persistent quiz editor: questions, choices, drafts, version checks | Reload persistence, completeness checks, and ownership tests pass | feat: create and save multiple-choice quizzes |
| [x] | 7. Build session lifecycle: preserved session snapshots, reusable quiz, lobby/codes/start/next/end | Unique codes, owner-only controls, stale-action rejection, immutable history | feat: manage classroom session lifecycle |
| [x] | 8. Add account-free joining: isolated guest client and restoration | Code/nickname join, refresh restoration, invalid/ended codes and duplicate nickname handling | feat: join sessions with code and nickname |
| [x] | 9. Add secure voting: active question and response confirmation | Concurrent duplicates and cross-session attacks fail; same-answer retry is safe | feat: enforce one response per question |
| [x] | 10. Add realtime questions: publication/subscriptions/recovery | Start/next/end reaches student client without refresh/polling; reconnect restores state (physical devices in card 15) | feat: synchronize classroom questions in realtime |
| [x] | 11. Add live results: response subscription and bars | Correct counts, deduplication, snapshot race and zero-vote tests pass | feat: display live classroom results |
| [x] | 12. Add persistent history: owned session list and details | Reopened history matches database; outsider denied | feat: review classroom session history |
| [x] | 13. Verify responsive/accessibility behavior | Mobile/desktop, keyboard, focus, feedback and connection states pass | fix: improve classroom accessibility and responsiveness |
| [x] | 14. Complete security and Kanban regressions | Real-token authorization, concurrency, original profiles/boards/cards/membership pass | test: verify classroom isolation and regressions |
| [ ] | 15. Deploy and verify two devices | Separate public Vercel app works; physical-device realtime and Kanban regression recorded | chore: deploy and verify classroom application |
| [ ] | 16. Finalize documentation/evidence | Setup, schema, public URLs, contribution record and requirement evidence accurate | docs: finalize classroom setup and contribution record |

Phases: foundation 1–3; database/security 4–5; quizzes/sessions 6–7; student participation 8–9; realtime/results 10–11; history/design 12–13; acceptance/deployment 14–16. Current stage: final responsive/security acceptance (cards 13–14); session history accepted, with individually unreported scenarios retained as pending. Cards 7–10 and approved game extensions are implemented and user-approved; remaining checklist items include explicit restoration, concurrency/reconnect and physical-device acceptance rather than unimplemented core flows. Host authentication accepted by the student. Foundation commit: 8b790ad. Lint/typecheck/webpack build, nine validation/access tests, HTTP route/redirect checks and real multipart invalid-form submissions pass on Node 25.2.1. Tool-run Supabase checks failed with DNS ENOTFOUND. The student subsequently ran the diagnostic in their own Terminal (both endpoints HTTP 200), then reported successful live login, refresh persistence, logout/protected-route checks and continued Kanban operation. These are student-reported results, not automated authenticated-session tests. Registration, explicit expiry/anonymous-JWT integration, and Node 24 checks remain pending.

## Testing and debugging

After relevant changes run targeted tests plus lint, typecheck and build once tooling exists. Use Node 24. Tests must cover validation/normalization, completeness, aggregation, zero counts, snapshot/event deduplication, old question-fetch rejection, stale saves/controls and subscriber cleanup.

SQL and ordinary-client JWT checks: owner A vs owner B; anonymous vs host RPC; unjoined vs joined student; own vs other responses; future-question denial; invalid composite relationships; duplicate identity/nickname/code; simultaneous duplicate vote; different-answer retry; vote racing with advance/end; frozen content and retained history. Use synthetic fixtures/rollback in isolated backend. Rerun Project 1 profile/board/card/membership authorization checks.

Failure tests: vote during initial snapshot, missed acknowledgement after persisted vote, disconnect/reconnect each interface, reload after vote, rapid host advances, two host tabs, auth expiry, and interrupted network. Inspect network to prove no timed polling. Debug input/network -> verified identity -> RPC/constraints -> grants/RLS -> publication/channel -> reconciliation. Log safe IDs/error codes, never credentials or full student records.

### Deployed two-device acceptance

1. Device A logs in as host and creates a two-question quiz/lobby.
2. Device B joins by code/nickname without registration; A receives the participant automatically.
3. A starts; B receives question without refresh.
4. B votes; A's count/bar updates without refresh. Target within two seconds on healthy network; record observed latency.
5. Reload B and try another vote: no duplicate response.
6. A advances; B receives next question automatically.
7. Interrupt B's network, change session state, reconnect; verify authoritative state recovery.
8. End, reopen history, compare totals; stop local server and confirm public site still works.
9. Record date/devices/browsers/network/outcomes and recheck Project 1 public behavior.

## Deployment and recovery

Create separate GitHub and Vercel projects using Next.js/Node 24. Use existing Supabase production URL/publishable key; keep secrets out of repository and screenshots. Preview deployments use isolated test backend. A fresh test backend needs Project 1 prerequisite schema (source its original migrations read-only) and synthetic data; never rerun that baseline on production.

Before shared changes capture a restorable backup/export and schema baseline. Validate new migrations in isolation. Apply reviewed Project 2 migrations in order; apply anonymous-profile compatibility before enabling anonymous Auth; configure publication only for new sessions/participants/responses. Verify actual anonymous-signin limits, classroom capacity and school-network WebSockets. No storage integration or service-role key is required.

Rollback to prior classroom deployment; disable new admission if necessary. Preserve all data. Do not drop tables or reset shared backend. Restore prior trigger only after disabling anonymous sign-ins and assessing existing guest identities. Environment changes require redeployment.

## Acceptance checklist

- [ ] Reused host auth/client/provider/framework/deployment conventions and UI patterns.
- [ ] Owned quizzes with multiple-choice questions persist after restart.
- [ ] Unique six-character code and owner-only start/next/end controls.
- [ ] Nickname/code join without manual account creation; current question arrives automatically.
- [ ] Database prevents duplicate voting; unauthorized relationships/functions denied.
- [ ] Provider Realtime updates questions and live bar counts without polling/refresh.
- [ ] Historical sessions, wording, totals and individual responses persist and are owner-only.
- [ ] Six required entities have documented PKs/FKs/constraints/permissions.
- [ ] RLS/RPC and normal-token tests pass; no frontend secret keys.
- [ ] Existing Project 1 records/tables/application preserved and regression-checked.
- [ ] Separate responsive host/student interfaces; large accessible buttons and vote feedback.
- [ ] Readable labeled bars; existing light theme retained (dark mode absent in Project 1).
- [ ] Requirements/schema in AGENTS; major files/functions explained; one feature per reviewed commit.
- [ ] Tests after each phase; physical two-device realtime test recorded.
- [ ] README setup/schema/deployment instructions and accurate Codex/student attribution.
- [ ] Approved scope update: 30-second rounds, correct-answer reveal and 1,000-point scoring work; ranked leaderboards and final podium are now approved; CSV, open-ended and word-cloud features remain excluded.

## Unresolved external facts and defaults

Project 2 deadline, full rubric/demo length, class size, actual Supabase settings/quotas and school-network support are not supplied/verified. Initial capacity target: about 30 students. Supabase documents a default anonymous-signin limit of 30/hour/IP; a shared school IP may need a higher configured limit. Check before classroom use.

Correct-answer grading and 30-second rounds were approved on 2026-12-17. Leaderboards and final podium were approved later in this session. No deletion UI, anonymous-account cleanup, or history expiry in v1. Duplicate prevention is per identity, not per physical person; clearing browser storage permits a new identity. Existing host credentials are shared, browser login across distinct site domains is not.

Sources checked during planning: https://supabase.com/docs/guides/auth/auth-anonymous ; https://supabase.com/docs/guides/realtime/postgres-changes ; https://supabase.com/docs/guides/auth/rate-limits .

### Card 4 history: isolated database safety (superseded by final results below)

Student screenshot confirms classroom-test is healthy (cgwzwbcpkzszvgxjsajj). Prepared supabase/test-setup/01_kanban_baseline.sql with empty-project guards and atomic installation, source hashes and six copied Project 1 regression files. Prepared 202612170001_anonymous_auth_compatibility.sql and anonymous_auth_compatibility.sql. Static source-preservation/function-diff checks pass. No SQL execution, test API identities, Auth settings change, environment switch, shared backend change or backup has occurred. Next user action: run the entire guarded baseline in classroom-test SQL Editor and report the result. Remaining card acceptance: migration, isolated SQL regressions, real-token/API checks and review before commit. Host authentication commit: 69f5b8f.

### Student-reported test database results

The student reports PASS for the complete guarded baseline, anonymous Auth compatibility migration, and anonymous_auth_compatibility.sql in classroom-test. The compatibility test reports its fixtures rolled back. These are student-run SQL Editor results, not Codex-executed database tests. Next: six copied Kanban regressions, beginning with stage4_security.sql, followed by real-token/API checks. No shared production migration or application environment change has been reported.

### Kanban regression results and final card 4 check (preparation history)

Student reports PASS for all six copied regressions in classroom-test: stage4_security, stage6_boards, stage7_columns, stage8_cards, stage9_movement, stage10_members. Screenshots show the corresponding PASS results and rollback statements. Prepared scripts/test-guest-auth.mjs and npm run test:guest-api for the remaining ordinary-token check. That script is fixed to the test project, prompts for its publishable key, creates one anonymous test identity, verifies provider identity/host guard, checks denied profile/board creation and no visible Kanban rows, and tests metadata escalation. It has NOT been executed remotely. Next: enable anonymous sign-in only in classroom-test, then run the test from the student's Terminal. Production/app environment still unchanged. Card 4 remains incomplete pending API results and review.

### Card 4 accepted results

Miguel provided the complete PASS output of npm run test:guest-api after enabling anonymous sign-in only in classroom-test. The provider-issued identity remained anonymous and failed the host predicate; its authenticated token could not read Kanban rows or create a profile/board; editable metadata did not grant host/Kanban permissions. Combined with the guest SQL regression and all six populated-fixture Kanban regressions, card 4 is complete. One anonymous Auth identity remains in the test project; no tokens were logged/saved. API reads supplement populated-fixture SQL checks and do not independently prove populated-row isolation. A full anonymous-token browser route/expiry test remains a later acceptance check. These are student-executed results. No original backend migration or application environment change occurred. No production backup is claimed; that remains required before later shared deployment.

### Card 5 progress: six classroom tables and read security

Database-safety acceptance committed as 98f25c8. Prepared 202612170002_classroom_schema_and_security.sql and classroom_schema_security.sql, plus TypeScript row/insert types. The migration creates the six prefixed tables, relational/unique/state constraints, five narrowly granted private read helpers and six SELECT policies; all direct writes are revoked. Future feature migrations add authorized write RPCs and question/choice count checks; this stage does not implement those mutations, quiz freezing functions or realtime publication. Original tables/functions/policies and application connection settings are unchanged. Static inventory/transaction/preservation checks, lint, typecheck and all nine auth tests pass. SQL migration/regression execution is pending in classroom-test; card 5 remains unchecked until validated/reviewed. Production backup and application remain untouched.

### Card 5 accepted results

Miguel supplied classroom-test SQL Editor screenshots showing PASS for the six-table migration and classroom_schema_security.sql, with fixture rollback. The schema/read-security stage is accepted. Local lint/typecheck/production build and nine authentication tests also passed. Write RPCs and their real-token tests are implemented/tested with their respective later feature stages; no production changes occurred.

### Card 6 progress: persistent quiz editor

Implemented quiz library, new/edit/view routes, title/questions/choices editor, question reordering/removal, explicit draft saves, retained local draft on errors/conflicts and locked-content view. Added authorized classroom_save_quiz JSON RPC: permanent-host guard, ownership, full payload validation (maximum 50 questions/six choices), quiz row lock, version comparison and atomic replacement of unhosted draft content. Empty drafts are valid; nonblank supplied questions/choices are required. A hosted quiz or any quiz with sessions rejects edits. Later session creation must acquire the same quiz lock. Added server validation/action, owned queries, typed RPC, six meaningful validation tests and rollback-only SQL regression.

Local lint/typecheck/build, all six quiz tests and nine auth tests passed on Node 25.2.1. Static authorization/transaction checks passed; NEW quiz migration and SQL regression have not run yet. No browser/real-token quiz save is claimed. No dependency added, no production or environment mutation occurred. The optional explicit npm run use:test-backend helper is prepared but NOT run: it verifies the test publishable key against the fixed test URL, preserves ignored original settings and updates ignored local settings only. After SQL checks, the student must explicitly switch/rebuild/restart and create a test host (Confirm email OFF in classroom-test for the existing no-email-flow behavior). Test accounts are separate from original Kanban accounts. Card 6 remains pending SQL/API/browser testing and review; next user action is installing the quiz-management migration in classroom-test.

### Card 6 accepted results

Miguel supplied PASS screenshots for the quiz-management migration and regression, switched the local app to classroom-test using the explicit helper, rebuilt/restarted it, disabled Confirm email in the test project, registered a second/test host, and reported successful quiz saving plus refresh/edit/save/refresh persistence. The screenshot shows the test host library. Core feature accepted. Multi-tab conflict, cross-host browser URL, mobile/keyboard and dedicated API negative checks remain final regression work; SQL tests already cover stale/outsider/guest saves. No production migration occurred.

### Card 7 progress: host session lifecycle

Quiz management accepted and committed as 7d229f7. Added create/resume lobby, six-character cryptographic server codes (five collision retries), start/next/end with revision checks, saved quiz freeze and editable copying. Private transition helper uses fixed operations behind three narrowly granted public RPCs; ownership is checked against provider identities. Session creation/copying lock quiz rows, transitions lock the session row, and later voting must use the same session lock. New session completeness requires one to fifty questions with two to six choices each. Old session codes remain unique and closed; no reopen/backward controls. Ending before start is supported. Repeated create resumes the existing active session.

Added host session route/controls, active session links and saved/complete-draft gating before hosting. Local dirty state disables hosting, and successful saves update the tracked saved snapshot. Locked quizzes offer a copy rather than editing historical content. Server actions verify every host and validate IDs/revisions; stale controls reload saved state via revalidation. No realtime/subscription, student joining/voting or chart functionality is claimed in this feature.

Local 19 tests (nine auth, six quiz, four session) plus lint/typecheck passed on Node 25.2.1. The session SQL migration/regression are prepared but not executed remotely by Codex. supabase/test-setup/02_install_and_test_sessions.sql combines them into ONE atomic install with savepoint-isolated fixtures; successful final commit keeps functions and removes only synthetic test records. Original separate migration/regression remain deployment/test sources. Parent locks, grants and bundle boundaries were statically checked. Card 7 pending SQL/browser verification/review. Full multi-client concurrency and realtime acceptance remain later stages.

### Card 7 review and transition

Miguel supplied the bundled SQL PASS screenshot (session controls installed/tested; fixture data rolled back), then reported the restarted browser session creation worked. He requested proceeding to student joining. Start/next/end and editable-copy browser checks remain acceptance follow-ups; their SQL simulations passed in his test project. No production change. Proceeding to card 8 under his instruction.

### Card 8 progress: student admission

Added a browser-only Supabase client with independent classroom-student-auth local storage (no host cookies), automatic anonymous sign-in on explicit Join, normalized code/nickname validation, accessible join form, membership confirmation and browser refresh restoration. A saved local session pointer is only a lookup hint: provider identity and table RLS authorize every restoration. Joining another session keeps the same student identity and preserves prior participants.

classroom_join_session derives caller from auth.uid and verifies authoritative auth.users.is_anonymous, locks the session row shared with lifecycle transitions, rejects new admission after ending, returns the same membership on retries without renaming, and enforces nickname uniqueness via the database index. No raw write grants or original Kanban changes. Students can read only their existing RLS-scoped records. Voting, automatic transitions and host participant roster remain upcoming features; the confirmation screen states this explicitly.

Added rollback-only SQL cases for normalization, idempotent admission, permanent/logged-out rejection, duplicate nicknames, raw write denial, current-question isolation, live late joining, ended restoration and denied fresh closed-session admission. Bundled install/test file 03_install_and_test_student_join.sql keeps installation and rolls back synthetic fixtures in a savepoint. Local lint/typecheck and 22 tests passed; remote SQL and ordinary-token Safari join/refresh checks await Miguel. No remote execution claimed.

Student admission review: Miguel supplied SQL bundle PASS and Safari screenshot showing Kirk joined RW5Y46 while Chrome remained the host. Refresh preservation was not independently confirmed. He identified that live questions and updates are missing and explicitly requested that working behavior; combining cards 9 and 10 student delivery in the next feature under his instruction.

### Cards 9–10: complete student live experience, pending remote review

Miguel rejected the admission-only placeholder as insufficient: a student in a live session must see the current question and host changes without refreshing. Implemented those related behaviors together at his request. `StudentLive` loads an authorized atomic snapshot, renders accessible radio choices and explicit submission, confirms saved answers, and automatically follows lobby/start/next/end using Postgres Changes. Realtime subscribes before snapshot loading; installed SDK supports `postgres_changes_options.wait` and the channel requests replication readiness. Own-response events restore confirmation across student tabs. Browser online/visibility recovery and channel resubscription reload authoritative snapshots; there is no timed polling. Disconnect/untrusted state pauses answering. Reconnect is an error recovery control, not the normal question navigation.

`createSnapshotLoader` invalidates older requests, buffers highest observed revisions, rejects backward snapshots and disposes pending work. Four tests cover slow fetches, reordered events, disconnected/unmounted reads and failure recovery. Snapshot RPC returns only caller's membership, session/current question/choices and own current response in one database snapshot; authoritative anonymous identity is required. Voting uses the lifecycle session lock, current live question checks, choice membership and unique participant/question constraint. Exact same-answer retries return the original response even after closure; changing an existing answer fails. No direct writes granted. Publication adds only sessions/participants/responses and preserves existing publication membership. No original Kanban object is changed.

Added SQL tests for unjoined/host/logged-out denial, lobby/future/late/ended vote denial, wrong-question choices, same-answer idempotency, changed-answer/raw-write rejection, own response isolation, and live/next/ended snapshots. Bundle `04_install_and_test_student_live.sql` installs migration 006, runs fixture tests under a savepoint and rolls back fixture data while retaining functions/publication changes. All 26 local tests pass, lint/typecheck pass. Remote SQL, ordinary-token browser voting, websocket start/next/end, reconnect and true simultaneous database concurrency remain to be verified; none are claimed from local checks. Host live charts and roster are still subsequent work.

Miguel supplied the live bundle SQL PASS screenshot and reported that the updated live student experience works. This is user-run SQL/browser evidence; full concurrent/reconnect/two-device acceptance remains pending. He now requests a scope change: one correct answer, 30-second rounds, automatic reveal, 1,000 points per correct answer and host advance only after round completion. His explicit request supersedes prior excluded timer/scoring requirements.

### Approved timed/scored scope update (pending test-project review)

Miguel reported live student questions now work, then explicitly requested one correct answer, 30 seconds to answer, automatic correct-answer reveal, points, and host next only after the round is over. This supersedes the initial timer/scoring exclusions; flat 1,000 points per correct on-time answer was stated as the implementation default. No speed bonus or leaderboard is added.

Added private answer keys with same-question FK and no direct client grants/publication, plus private immutable round history recording server start/deadline and point policy. Migration 007 updates atomic quiz saving/copying, requires a correct answer before new hosting, creates 30-second deadlines on start/next, rejects early next/end and late new votes, and timestamps votes at the locked acceptance decision. Repeated same-answer submission returns the existing response and cannot duplicate points. Snapshot reveals the current correct choice only after deadline; computes own score from persisted accepted responses, frozen answer keys and expired rounds. Other student answers/points are not exposed. Existing sessions stay untimed; existing hosted quizzes need an editable copy with answer keys for new games. No legacy correct answer is guessed.

Editor adds one Correct radio per choice, adjusts key index when a choice is removed and preserves keys when copying. Host/student countdowns use server remaining time plus monotonic local elapsed time; browser ticks do not make network requests. One snapshot fetch on expiry reveals answer/points and unlocks controls. A page refresh or late join uses remaining deadline. Realtime/reconnect resynchronizes as before. Local tests cover answer-key validation, exact expiry, remaining-time restoration plus prior 26 cases. SQL fixture tests cover private key isolation, missing/invalid keys, early transition denial, right/wrong/unanswered scores, late rejection, idempotency, copied keys, next-round reset and final score preservation. 05_install_and_test_timed_rounds.sql is the atomic test-project install/savepoint regression bundle. Remote SQL, ordinary-token timed play, tampered requests, and physical-device timing remain pending. Earlier stage-specific lifecycle tests assume untimed games; use the updated timed regression for the new rules.

Timed-game local validation completed: lint, strict typecheck, production webpack build and all 29 tests passed on Node 25.2.1. New SQL/bundle has not yet been executed remotely. Editor initial saved-state serialization was normalized so a freshly opened saved quiz is not incorrectly considered dirty due to answer-key property ordering.

Timed scoring review: Miguel supplied the bundle 05 SQL PASS screenshot and viewed the updated correct-choice editor. Timed end-to-end play was not explicitly reported. He now requests speed-based scores, early closure once all joined students answer, ranked leaderboards and a final third/second/first podium. This explicit instruction supersedes flat scoring and the previous leaderboard exclusion.

### Approved speed scoring / all-answered / leaderboard scope (pending remote review)

User explicitly requests decreasing points with response time, immediate closure when all students answer, high-to-low leaderboard and final third/second/first podium. Implemented new-session scoring_mode speed; existing sessions/rounds default flat to preserve prior results. Correct on-time answers earn round(1000 * (1 - elapsed/60)), clamped 500–1,000; wrong/unanswered zero. Accepted timestamps and original 30-second deadlines are server-controlled; shortening a round never changes its score denominator. Private score/ranking functions have no client execute grants.

Final vote checks all joined participants under the lifecycle/admission session lock, persists round.closed_at/session.question_closed_at and increments session revision, which delivers closure to all authorized clients. Votes after closure are rejected, exact retries idempotent, new joins cannot reopen it. Currently joined identities include disconnected students; unanswered participants wait until the deadline. Empty lobbies do not close by vacuous truth because closure is triggered only by a real accepted vote. Late arrivals after early closure watch the reveal and join the next question normally.

Authorized host/student snapshots expose nickname/rank/completed-round totals only after closure or at final results. Raw participant/response RLS remains unchanged. Ranking is points descending, then total correct-answer time ascending, then joined_at/ID for deterministic ties. All students, including zero-score participants and identities later administratively deleted, remain represented. Host subscribes before snapshots to session/participant/response changes, shows joined/answered counts and resynchronizes on reconnect; stale forms are disabled while revision catches up. Student existing session subscription receives early closure, reveals points/answer/leaderboard without refresh. New question clears closure and hides current unfinished ranking contributions.

FinalPodium reveals available top-three entries in third/second/first order, two seconds apart, with server ended_at based recovery, local monotonic elapsed time and no network polling. It handles 0–2 participants without inventing winners, provides Show all results, and respects reduced motion. Host final screen foregrounds winners; students see the same podium with their row highlighted in subsequent full rankings. Podium presentation animation is separate from durable database ranking.

Added SQL regression for exact curve values, partial/full answer closure, speed ordering, replay safety, privacy, late joins, next reset, time-up fallback, final ranking and empty lobby. Bundle 06_install_and_test_speed_leaderboard.sql installs migration 008 and rolls back synthetic fixtures via savepoint. Two local podium tests verify sequencing/small classes/refresh completion. Local lint/typecheck and all 31 tests pass. Database and ordinary-client multi-student play/reconnect/concurrency/podium checks are pending; no remote execution claimed. No original Kanban source, tables or production settings changed.

Speed/leaderboard database review: Miguel supplied the classroom-test bundle 06 PASS screenshot. Multi-student browser/podium testing remains pending. He next requests immediate answer submission on a single click, removing the normal separate Submit step; proceeding with this UI change under his instruction.

### Single-click answer submission (pending browser review)

Student request: replace answer selection plus Submit with immediate submission on click. Answer choices are now accessible buttons (click/tap/Enter/Space), with the existing voting RPC called using the clicked choice ID. A synchronous attempt guard blocks rapid repeat/change clicks before rerender, and controls lock immediately. Saving/saved/waiting/reveal states remain visible. An uncertain failure retains the original choice and offers Retry saving answer; reconnect can restore confirmation or retry that same choice. Late previous-question results do not overwrite the next question's errors/state. Existing authoritative deadlines, early closure, speed scores and duplicate-vote constraints are unchanged; no new SQL required. Local lint/typecheck/build validation and browser review are the remaining checks for this UI edit.

Single-click UI checks: lint, strict typecheck and production build passed. No new SQL. Miguel now explicitly requests editing/reusing the same library quiz without managing separate copies; proceeding with automatic hidden historical revisions and one visible editable library entry. Browser single-click verification remains pending.

### Reusable editable quiz library (approved scope; pending remote review)

Miguel rejects managing separate copies after hosting and wants the same quiz editable/reusable for the next class. Implemented a stable library_id and one non-archived revision per library (partial unique index). Existing quizzes each become their own library; existing separately created copies are not silently merged. A before-insert trigger assigns new root identity. Save validates permanent owner, locks stable root then current revision and verifies expected ID/version. Editing hosted content archives only that revision and writes a new current draft with fresh question/choice IDs under the same library. Prior sessions/answer keys/responses/rounds remain unchanged. Unhosted draft saves update in place. New session creation uses the same root lock and resumes any active session across revisions rather than starting a second game.

Library lists one current entry and links the stable root. Editor resolves root/old bookmarks to current content, always enables editing, removes Make editable copy and retains ordinary Save changes/Create live session. Save action returns the new current ID for consecutive saves/hosting without navigating to separate quiz entries. Old session pages explicitly load their exact historical revision and link back to the stable library editor. Edits made during an active session apply to the next session; the active game remains unchanged. Stale tabs cannot overwrite or host older revisions. Classroom table/RLS ownership boundaries remain, and original Kanban objects are untouched.

Migration 009 plus reusable_quiz_library.sql are bundled in 07_install_and_test_reusable_quizzes.sql using atomic installation/savepoint fixture rollback. SQL regression covers one visible entry, editing a live quiz, saved history/key/score preservation, active-session resume across revisions, stale saves/hosting, ordinary draft saves without extra revisions, next-class content, owner/student isolation and increasing versions. Local lint/typecheck/build pass. New remote SQL, ordinary-host browser successive saves/refresh/rehost and true concurrent root-lock behavior remain pending. Earlier locked-copy requirements/tests describe superseded stages; this update replaces that workflow.

### User approval and remaining delivery work

Miguel supplied the reusable-quiz bundle 07 SQL PASS screenshot and then explicitly stated he is satisfied with the changes. Functional experience accepted: host auth/edit/reuse/session controls, student joining, single-click voting, live transitions, timed/speed scoring, all-answered closure, leaderboards and podium. This approval is not evidence that all pending concurrency/reconnect/mobile/two-device/security scenarios ran. Preserve those final checks honestly. Next remaining implementation: live answer-choice bar counts and an owner-only session-history browsing UI. Then responsive/keyboard checks, ordinary-token/concurrency and original Kanban regressions, backup/shared deployment and real-device verification, final documentation/evidence. No production deployment has occurred.

### Card 11: host answer-count bars only (pending review)

User explicitly authorizes host answer charts while preserving all earlier fixes. Added a standalone HostAnswerChart with choice letters/text, numeric counts, proportional bars, zero-answer state and connection freshness wording. It renders only during the host's live-question screen alongside existing controls; the leaderboard/podium branches are preserved. Existing host subscriptions already reload snapshots on response events. Counts are replaced from a fresh authoritative snapshot rather than incremented, so retries/replayed events do not inflate totals. Current question ID guards prevent old counts being rendered under a different question.

Migration 010 extends only classroom_host_round with answer_counts: ordered choices left-joined to responses filtered by current session. All original snapshot fields and authorization are retained verbatim; scoring, early-close, leaderboard, student snapshot, voting, library-editing functions and RLS grants are untouched. No new subscription, timer or dependency is needed. Frontend row type gains the count array. SQL regression tests zero counts, ordered choices, exact same-answer retry, 2/1/0 totals, next-question reset, same-quiz different-session isolation, existing early closure/leaderboard and student/outsider/logged-out denial. Bundle 08_install_and_test_host_charts.sql wraps installation and savepoint-isolated fixture checks.

All 31 existing local tests pass; lint/typecheck pass. Protected leaderboard.tsx, student-live.tsx, quiz-editor.tsx and quiz/session actions were hash-checked unchanged for this feature, and the snapshot change was checked to be exactly the added answer_counts field. Remote SQL and ordinary-host live chart/browser/reconnect review remain pending. No production or original Kanban changes.

Miguel supplied the bundle 08 SQL PASS screenshot, then reported the host charts work perfectly. Card 11 accepted; proceeding to the planned owner-only session history browsing UI. Game/leaderboard behavior must remain unchanged.

### Card 12: owner-only session history (pending browser review)

After Miguel accepted the charts, added Session history navigation, paginated completed-session listing and saved-session detail routes. Lists include exact historical quiz title/code/end time and scoring mode, even after the quiz has been edited. A typed many-to-one FK relationship permits an inner-joined owner filter in addition to RLS. Detail pages require a permanent host, verify ownership through existing loadHostSession, and load the exact archived quiz revision. Other-owner/invalid IDs return no result; ongoing sessions redirect to their existing host screen.

Details reuse the existing leaderboard without changing it, show final scores for scored games, saved per-choice counts and individual nickname/answer/correct-or-incorrect rows. Missing answers and never-presented questions are distinct. Older questions without answer keys show Recorded rather than fabricated grading; unscored legacy games are labeled unscored. Dates are explicitly UTC. Answer-count component gains an optional saved caption; default live behavior is unchanged. Navigation wraps on narrow host screens; existing game/student/editor/scoring/action files were hash-checked unchanged.

Data access uses existing SELECT policies and authorized host-round/answer-key RPCs; no SQL migration, mutations or publication changes. Participant/response reads paginate until an empty page, avoiding the usual 1,000-row truncation and lower server caps; errors never return a partial report. Only selected record fields are loaded, and Auth identities are not rendered. History list pages contain 25 sessions with next/previous navigation.

Five tests cover over-1,000 records under a smaller server cap, fail-closed pagination, malformed page numbers, historical wording/correct/incorrect/missing answers, session isolation, unpresented questions and legacy grading. All 36 local tests and lint/typecheck pass; production webpack build passed, including both new history routes. Remote history browser/outsider URL checks remain pending, along with final cross-device/concurrency/mobile acceptance. No new SQL or production changes.

Session history review: Miguel said “good” after the history feature and asked to proceed. Accepted for its feature commit; browser screenshot/outsider-ID/mobile checks were not individually supplied, so do not record those as separately executed. Next: final acceptance/security/regression preparation. Computer-use inventory currently reports no connected apps/browsers; automated visual/keyboard checks cannot run here.

### Final acceptance preparation (not yet a remote PASS)

Added scripts/test-acceptance.mjs / npm run test:acceptance. It reads ignored .env.local public configuration but fixes every provider connection to classroom-test; mismatched URL/non-publishable keys are rejected. Config-only mode makes no network requests/mutations and passed locally. A preflight checks the local app and test-project Confirm email OFF before creating 2 QA host identities, 3 anonymous identities, 2 quizzes and 2 sessions. These test identities/game records remain; generated credentials/tokens are only in memory and are never printed/saved. A synthetic test Kanban board/card is created and removed through its own owner RPC. No production URL or administrative key is accepted.

The live script tests provider-issued JWTs, owner/outsider/guest access, stale saves, raw-write denial, join retry, future-question privacy, simultaneous same/different answers, host/vote races, all-answered close, chart totals, ranked scores, Realtime revisions/resubscription snapshot recovery, an actual 30-second wait and late vote rejection, final scores, stable editable library and preserved historical wording/scores, normal-cookie history/guest/outsider route access, metadata escalation and populated test Kanban profile/board/card/movement/membership regression. SDK objects/tokens/passwords/stacks are not logged. It requires the student's actual Terminal network and the running app; this environment still has no connected browser and historically fails external DNS. The full live script has NOT been executed remotely.

Local syntax check, config-only destination guard, lint/typecheck and all 36 unit tests passed. Original sibling Kanban git status is clean. Runtime remains Node 25.2.1; Node 24 validation is still pending. Manual small-screen/keyboard/true browser network-interruption and physical two-device tests are still needed and are not covered by a programmatic API/WebSocket test. No new game behavior or SQL was changed for this acceptance preparation.

### Student-run full acceptance PASS (2026-12-17)

Miguel supplied the complete Terminal screenshot of npm run test:acceptance ending in PASS. All reported groups passed: ordinary-token owner/outsider/guest permissions/stale saves/join retry; simultaneous duplicate/different answers, early close, private reveal, charts and ranked scores; provider Realtime revisions/resubscription recovery and host/vote transaction races; actual deadline/missing-answer fallback/final scores; reusable library plus original history wording/scores and owner/guest/outsider HTTP route authorization; cross-session/metadata denial and populated Kanban profile/board/card/movement/membership regressions. The synthetic Kanban board was removed. Two QA host identities, three anonymous identities, two quizzes plus one hidden historical revision and two ended sessions remain only in classroom-test. No production records changed and no credentials/tokens were logged/saved. These are student-executed integration results, not Codex-run remote tests.

Remaining: manual narrow-screen/keyboard and true browser network interruption, Node 24 validation, restorable production baseline/backup before shared migrations, separate public deployment and physical two-device acceptance, final documentation/submission evidence. No need to repeat the passing full integration suite without a relevant change/failure.

### Manual prepublication checks and deployment preparation

Miguel reported “done” for the requested narrow Safari/no overlap, Tab/Enter answer and brief Wi-Fi reconnect/no-refresh recovery checks. These are user-reported desktop browser checks, not physical-phone evidence. Functional cards through 14 accepted; publication and two-device/final docs remain. No game code changes were needed.

Prepared Node 24 GitHub CI with no provider credentials, .nvmrc, separate Vercel framework/build config and source-upload exclusions for local env/backups/generated files. Updated placeholder env instructions and DEPLOYMENT.md. Tracked-source scan found no secret/JWT/actual public keys; only .env.example is tracked. Original Kanban git status remains clean. GitHub and Vercel tools/CLIs are unavailable and no browser surfaces are connected, so creating/linking the separate remote repository requires Miguel's existing browser account. The known Kanban origin identifies miguelhernandez-crypto; the new repository does not yet exist/has not been verified. No remote origin, push, Vercel project/deployment or production migration is claimed. Production still requires a restorable baseline before shared SQL.


### Public deployment and README handoff (2026-12-17)

Miguel created and pushed the separate public GitHub repository, supplied green Node 24 CI evidence for 67ce865, configured the separate Vercel project using classroom-test, and supplied Vercel Ready evidence for 3a47801 at https://live-classroom-poll.vercel.app. The initial deployment failed because the unanchored supabase exclusion also removed application client modules; the deployment-only fix restricts it to /supabase/. All 51 tracked source files passed an inclusion check, while root SQL and local environment files remain excluded. No gameplay code changed.

After the requested public computer-host/phone-student game check, Miguel reported “done” and requested README completion. Record this as user-reported physical-device acceptance; exact device/browser/network details and individual scenario evidence were not provided. README now documents the current features, real URLs, setup, security, test evidence and honest contribution split, replacing stale stage-by-stage status. Original shared-backend backup/migrations are still pending; publication on classroom-test does not complete that requirement. Course submission screenshots remain to be supplied.
