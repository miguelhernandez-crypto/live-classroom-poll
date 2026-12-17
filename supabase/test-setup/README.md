# Isolated database preparation

Target: **classroom-test**, reference `cgwzwbcpkzszvgxjsajj`, as shown in the student's dashboard screenshot. This is a separate empty project inside the same organization. Supabase's main-branch PRODUCTION badge does not mean it is the existing Kanban project; verify the project name/reference each time.

Do not run these setup/test files in the existing Kanban project. Do not change either application's environment values yet. The currently running classroom app still uses the original backend and existing host accounts.

## Run order in the test project's SQL Editor

Use the postgres role. Run each complete file separately, without selecting a subset. Never remove a guard/check to make an error disappear.

1. `01_kanban_baseline.sql`: run once in the empty test project. It combines Project 1's six original migrations into one transaction. Only their outer transaction boundaries were replaced; schema, functions, RLS and grants are preserved. Existing public tables, Auth users or the profile function cause refusal. Success: `PASS: empty test project baseline installed; no production data copied.`
2. `../migrations/202612170001_anonymous_auth_compatibility.sql`: change the test project's profile function to skip provider-marked anonymous identities. Success: `PASS: anonymous Auth compatibility installed; existing email behavior preserved.`
3. `../tests/anonymous_auth_compatibility.sql`: simulate anonymous/permanent identities with temporary fixtures. Success: `PASS: guest isolation and permanent profile compatibility; all fixtures rolled back.`
4. Run each copied original regression in `regression/`, separately in this order: stage4_security.sql, stage6_boards.sql, stage7_columns.sql, stage8_cards.sql, stage9_movement.sql, stage10_members.sql. Each file ends with ROLLBACK and its own PASS message. These cover the existing profile, board, column, card, ordering and membership behavior.

If an error occurs, stop and share the error text. Do not rerun setup or remove ROLLBACK. If the SQL session remains in an aborted transaction, issue ROLLBACK before retrying a corrected test.

The baseline installs empty Kanban-shaped tables here solely to reproduce the shared-backend environment. It copies no production accounts, boards or cards. It does not add the six classroom tables; those belong to the next stage. `source-manifest.json` records original migration SHA-256 hashes for provenance; regressions are original files with a test-only comment prepended.

## What the compatibility migration changes

It replaces only `private.sync_auth_profile()`. The authoritative `auth.users.is_anonymous` field controls the early return. Permanent-email creation/synchronization and execute restrictions remain unchanged. No tables, policies, existing records or Auth settings are changed by this migration. Raw user metadata cannot grant the anonymous exception.

The test checks anonymous insert/metadata update without a Kanban profile, permanent insert/name/email synchronization, rejection of permanent identities without email, no guest Kanban reads/raw writes/board creation/rename, existing host board creation, conversion compatibility and preserved trigger execution restrictions.

SQL fixtures are not actual provider-issued identities/tokens. The Auth API must also be tested before approval: enable anonymous sign-in **only in classroom-test after the SQL checks pass**, then verify real anonymous identity creation and Kanban access denial with ordinary tokens. An isolated app/API client must use the test project's public URL/key; do not replace the live app's environment configuration without a separate explicit environment switch. Miguel subsequently ran the real-token test successfully; see the results below.

## Production remains unchanged

Do not apply this baseline to production. Before any later shared-backend deployment: capture a restorable database backup/schema baseline, finish the isolated SQL/API regression checks, review the migration, and then apply only the reviewed compatibility/new classroom migrations. Never reset the backend or rerun Project 1 initialization. A production rollback must first disable anonymous admission/sign-in before restoring the old email-only function. No production migration is authorized by these test instructions.

## Evidence

Files prepared and statically reviewed locally. No PostgreSQL engine/CLI is installed in the tool environment, and its external DNS is unavailable. No remote SQL was executed by Codex. The student subsequently reports PASS for baseline, compatibility migration, guest SQL regression and all six original regressions. Screenshots confirm the Kanban regression PASS messages. Codex did not execute those queries. Miguel also provided a successful real-token check; see below.

Reference: https://supabase.com/docs/guides/auth/auth-anonymous

## Final ordinary-token check

After enabling anonymous sign-in only in classroom-test, run `npm run test:guest-api` from this repository in your own Terminal. Paste only the test project's publishable key when prompted. The script fixes the URL to this test project and does not use application environment files. It creates one anonymous Auth identity, checks real-token permissions and the permanent-host predicate, and tests metadata escalation. Identity persists in test Auth users; no cleanup/deletion is performed. No actual run is claimed until the student provides output. A full anonymous-token browser route test is not covered by invoking the predicate directly.

### Accepted real-token result

Miguel reported all PASS messages from npm run test:guest-api. Provider verification, host predicate rejection, Kanban isolation/denied creation and metadata escalation checks passed. One anonymous Auth identity remains in classroom-test. No raw tokens or production records were logged/saved/changed. Codex did not execute this remote test. Anonymous browser-route and expiry checks are not covered by this script. All SQL and API checks for this preparation stage are now accepted.

## Next feature: classroom schema/security

The prerequisite setup, compatibility test, six Kanban regressions and real-token guest API test have passed based on Miguel's supplied results. Do not rerun the baseline. In classroom-test SQL Editor, the next file to run is ../migrations/202612170002_classroom_schema_and_security.sql. Expected result: PASS: six classroom tables, constraints and read policies installed; direct writes denied. Then run ../tests/classroom_schema_security.sql as a separate complete query; expected result: PASS: classroom constraints, owner/student isolation and preserved history; all fixtures rolled back.

These new files are prepared but have NOT yet been executed. Run each once as instructed and stop on error. The website still uses the original backend; its empty host quiz page is unchanged. Write RPCs, application management flows and realtime publication come in later feature stages.

Accepted update: Miguel reports PASS for the classroom schema migration and rollback-only security test, supported by SQL Editor screenshots. Do not rerun those migrations. The next migration will add authorized quiz writes.

## Next feature: quiz management

Schema/read-security migration and SQL regression passed as reported by Miguel (commit 06520e2). The next files are ../migrations/202612170003_quiz_management.sql and ../tests/quiz_management.sql, each as a complete new query in classroom-test. Migration expected result: PASS: authorized atomic quiz saving installed; direct table writes remain denied. Test expected result: PASS: quiz drafts, atomic saves, stale-version protection and host permissions; all fixtures rolled back. These NEW files are pending execution.

Only after these pass, explicitly switch the local app with npm run use:test-backend, rebuild/restart, and register a test host with Confirm email OFF in classroom-test. The helper has not run and current environment still points to the original backend. Test accounts are isolated; do not expect existing Kanban credentials to authenticate on the separate test backend until you register there. No production SQL has been applied.

Quiz-management update: Miguel supplied PASS screenshots for the migration and SQL regression and confirmed quiz saving/editing/refresh persistence in the test-backed website. The explicit local environment switch and test host registration have now occurred. Do not rerun the setup or earlier migrations.

## Host session feature: one query

Quiz SQL and browser save/edit/refresh checks are accepted (7d229f7). Next use 02_install_and_test_sessions.sql in classroom-test. It embeds the session lifecycle migration before a savepoint, then the rollback-only fixture tests, and finally rolls back to the savepoint and commits. A failure prevents successful installation; stop and share errors. On success, no duplicate standalone migration run is needed. Expected result: PASS: session controls installed and tested; all test fixtures rolled back.

The source migration is ../migrations/202612170004_session_lifecycle.sql; standalone regression is ../tests/session_lifecycle.sql. The bundle was generated from those files with their outer transaction/footer statements replaced, preserving all function/test bodies. No session SQL has been executed yet by Codex. Original Kanban backend remains unchanged. After PASS, restart the classroom server in the student's own Terminal and verify host lobby/start/next/end, reload persistence, locked content and editable copies. Student admission, votes and realtime come later.

## Student admission bundle

After the session lifecycle bundle passes, run all of `03_install_and_test_student_join.sql` in classroom-test. It installs migration 005 and executes `../tests/student_join.sql` fixtures inside a savepoint; the successful commit retains only the function. Expect `PASS: student joining installed and tested; all test fixtures rolled back.` The standalone migration/test remain sources for deployment and regression. New joins use anonymous identities only, nickname uniqueness and the lifecycle session lock. No original Kanban objects change.

## Student live bundle

After admission, run `04_install_and_test_student_live.sql` once in classroom-test. The bundle installs migration 006 functions and publication additions, isolates SQL regression fixtures with a savepoint, and commits only the installation. Expected result: `PASS: live questions, voting and realtime installed and tested; all test fixtures rolled back.` Original source: `../migrations/202612170006_student_live_voting.sql` and `../tests/student_live_voting.sql`. Then restart the built application and verify Safari automatically follows Chrome start/next/end and submits one persistent answer per question. Real WebSocket/concurrency behavior requires ordinary-client testing; SQL fixtures alone do not establish it.

## Approved timed-game scope

After bundle 04 passes, run all of `05_install_and_test_timed_rounds.sql` once in classroom-test. It installs migration 007 and rolls back only synthetic fixtures. Expected: `PASS: 30-second rounds, correct answers and points installed and tested; all test fixtures rolled back.` No guessed keys or scores are applied to existing records. Old hosted quizzes require Make editable copy, correct-choice selection and save before creating a new timed game. Earlier stage-specific regressions assume their original untimed rules; `../tests/timed_scoring.sql` verifies the new deadline/scoring contract.

## Speed scores and leaderboard bundle

After bundle 05, run all of `06_install_and_test_speed_leaderboard.sql` once in classroom-test. Expected: `PASS: speed points, early finish and leaderboards installed and tested; all test fixtures rolled back.` Installation persists; synthetic fixtures are rolled back under a savepoint. Migration 008 and `../tests/speed_leaderboard.sql` are the source files. Existing games retain flat scoring; create a new session to use speed scoring. Reuse the quiz without a new copy if its answer keys already exist. Three isolated student identities are needed to see all three podium places; one/two-player games show only actual winners.

## Reusable editable library

After bundle 06, run `07_install_and_test_reusable_quizzes.sql` once in classroom-test. Expected: `PASS: editable reusable quizzes installed and tested; all test fixtures rolled back.` Migration 009 and `../tests/reusable_quiz_library.sql` are the sources. The library becomes editable after hosting, while session revisions/history stay intact. Restart/reload the app, edit/save the existing quiz directly and reuse it for the next class; mandatory copying is removed. Prior independently created quiz cards remain separate. Fixture tests verify history/answer-key/score preservation, one visible entry, active resume across revisions, stale-version protection and isolation. Earlier stage lock/copy tests are superseded by this behavior.

## Host answer chart bundle

After bundle 07, run `08_install_and_test_host_charts.sql` once in classroom-test. Expected: `PASS: host answer charts installed and tested; all test fixtures rolled back.` Migration 010 extends only the authorized host snapshot with ordered current-session/current-question choice counts. Scoring, voting, leaderboard, podium, editing and student snapshots are unchanged. Tests cover zeros, exact retry deduplication, 2/1/0 counts, resets/isolation and host-only access; fixture data is rolled back under a savepoint. Restart/reload the app and verify host bars update as students answer.
