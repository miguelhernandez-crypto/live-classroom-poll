# Classroom Live deployment

Current state: local implementation and student-run isolated integration checks pass. Narrow Safari, keyboard answer selection and Wi-Fi reconnect were reported working by Miguel. GitHub push and Node 24 CI passed (student screenshots, commit 67ce865). The first Vercel build failed because the unanchored `supabase` ignore rule also excluded `src/lib/supabase`; it is now restricted to `/supabase/`. An ignore-pattern check confirms all tracked application source remains included and root SQL/local environment files remain excluded. A successful Vercel deployment and physical-device checks are pending. The original Kanban production backend/application remain unchanged.

## 1. Separate GitHub repository

Create an empty repository named `live-classroom-poll` in the same GitHub account used for Kanban (`miguelhernandez-crypto`). Do not initialize README, .gitignore or a license there; the complete local history already exists. This is a separate repository from `Kanban-board`. Confirm the created repository URL before adding its origin/pushing.

The source is ready in this directory. Local environment files, backups and deployment metadata are ignored. `.env.example` contains only placeholders. Never upload a database dump or administrative key.

`.github/workflows/ci.yml` runs install/lint/typecheck/all local tests/build using Node 24, with nonfunctional public placeholders and no database credentials. It is prepared but not yet run on GitHub. Confirm the workflow passes before final deployment. The local tool runtime is Node 25.2.1; this workflow supplies the still-required Node 24 check.

## 2. Preserve the shared production baseline

Before applying any classroom SQL or enabling anonymous sign-in on the original Kanban Supabase project, capture a verified restorable backup/schema baseline. Keep exports outside the repository, verify the exact project identity and record backup location/date/restore method privately. The original plan requires this before shared changes. An isolated test PASS is not a production backup.

Only versioned `supabase/migrations/202612170001_...sql` through `202612170010_...sql` belong in production, in order, after the backup. Never run the test baseline, test-setup bundles or synthetic regression fixtures there. Migration 001 preserves permanent profile behavior and skips authoritative anonymous identities; anonymous sign-in is enabled only after compatibility/schema migration checks. No initial Kanban migrations are rerun.

The local `.env.original-backend.local` backup is ignored and contains only the prior app connection configuration; it is NOT a database backup. Current `.env.local` still targets classroom-test. Do not switch it to production merely to publish a preview.

## 3. Separate Vercel project

Import `live-classroom-poll` as its own Vercel project, never attach it to the Kanban deployment. Framework: Next.js; root: repository root; Node: 24.x. `vercel.json` specifies `npm ci` and the verified webpack build. No custom output directory or start command is needed for the Vercel framework integration.

Set these two variables for the intended deployment environment:

- `NEXT_PUBLIC_SUPABASE_URL`
- `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`

Preview deployments must use classroom-test. Final production uses the original shared Supabase URL/publishable key ONLY after the verified backup and reviewed migrations are applied. Never use service-role/secret keys. Public variable changes require a new build/deployment. Keep the production email-confirmation setting intact; if confirmation is enabled, complete the provider email flow or use an already confirmed host. The test project's Confirm email OFF setting is not a production recommendation.

For phone verification before any shared changes, a separate preview can use the already verified classroom-test backend; do not treat that preview as completion of shared-production setup. Record the actual URL returned by Vercel; none is invented here.

## 4. Physical two-device acceptance

Use the actual HTTPS deployment URL (127.0.0.1 only refers to the same computer):

1. Computer: sign in as a confirmed host and create a session.
2. Phone: open `/join`, enter code/nickname; verify the layout and single-click answers.
3. Start/next/end on the computer; verify phone changes without refreshing.
4. Answer at different speeds with multiple identities, check early finish/timeout, counts, ranks and final available podium places.
5. Disconnect/reconnect the phone network and verify authoritative recovery, saved answer and no duplicate points.
6. Reopen history, edit/reuse the same quiz, verify prior results remain unchanged.
7. Recheck the original Kanban public site and permanent login/profile/board/card/member behavior.

Record date, deployment URL, device/browser/network and outcomes honestly. Check actual anonymous-signin limits and school network WebSocket access for the planned class size before real class use. Clearing browser storage still permits a new anonymous identity; this is per-identity voting, not proof of a unique physical person.

## 5. Handoff

Update README with the actual repository/public URLs and physical-device evidence. Preserve truthful Codex/student contributions and remaining limitations. Finalize submission screenshots and the requirements mapping. Deployment rollback uses the prior app version while preserving session data; never reset/drop the shared database.

Primary setup references checked for deployment configuration:
- https://vercel.com/docs/functions/runtimes/node-js/node-js-versions
- https://github.com/actions/setup-node
