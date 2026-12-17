# Live Classroom Poll and Quiz Tool

Project 2 for Miguel Hernandez's Web Development final: a real-time classroom quiz application in development built with Codex assistance.

**Current status:** the website foundation is runnable locally: responsive homepage, illustrative results chart, host/student entry pages, and a custom 404 page. Host sign-in, student joining, quizzes, voting, realtime and history are not implemented yet. No database migrations, live settings changes, or deployment have occurred. Documentation was approved and committed as 75bb1e4; the website foundation awaits review before its feature commit.

- [Development instructions and database contract](AGENTS.md)
- [Implementation plan, task cards, testing, and deployment procedure](PLAN.md)
- Local Git repository initialized; GitHub repository not created yet.
- Public classroom URL: not deployed yet.

## Intended behavior

Hosts reuse existing Supabase credentials, create persistent multiple-choice quizzes, share six-character codes, control questions, watch live bar-chart results, and review historical responses. Students join with a nickname and code without manual registration. Automatic anonymous Supabase identities enforce per-participant voting permissions. Supabase Realtime delivers updates without timed polling.

This is separate from the sibling Kanban application. The production backend will be shared, with six classroom-prefixed tables. Kanban tables and data must be preserved. Light mode is retained; timers, scoring/leaderboards, CSV, open-ended answers, and word clouds are excluded.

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

Future environment configuration will require NEXT_PUBLIC_SUPABASE_URL and NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY only. Commit placeholders, never .env.local or administrative keys. Host and student clients must use separate session storage. Existing hosts log in separately on the new domain.

Database setup must distinguish an existing production backend from a fresh test backend. Production already has Project 1's schema: never rerun its initial migrations or reset that database. Fresh isolated testing requires that prerequisite schema plus synthetic records. New migration filenames and exact commands will be documented only when implemented and verified.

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

Documentation checks passed for the original three documents, six schema entities, 16 task cards and links. Website lint and TypeScript checks passed. The production webpack build passed, prerendering /, /login, /join and the not-found page. HTTP checks verified 200 responses, expected page content, served CSS including mobile rules, and a 404 response for an unknown route. These checks ran on Node.js 25.2.1 because Node 24 was not installed; a Node 24 run remains pending. Browser automation reported no connected browsers, so visual desktop/mobile and keyboard checks remain pending. No application unit tests were added for this static foundation. SQL, ordinary-token security and physical-device realtime checks remain pending. PLAN.md specifies the testing order and exact two-device scenario. Do not interpret planned checklists as completed verification.

## Contributions

### Codex

- Inspected Project 1 source/configuration/instructions/migrations/tests read-only.
- Drafted the implementation plan and architecture following the student's requirements.
- Created README, AGENTS.md and PLAN.md; initialized the separate local repository and committed reviewed documentation.
- Implemented the public website foundation and shared branding/entry components, adapted framework configuration, and copied reusable Supabase config/browser/server helpers from Project 1.
- Installed dependencies and ran lint, typecheck, production build and HTTP checks.
- Has not implemented authentication, quizzes, session logic, realtime, migrations or deployment.

### Miguel Hernandez

- Supplied project requirements and preservation constraints.
- Selected a separate application/repository and automatic anonymous student identities.
- Approved beginning implementation of the plan.
- Will manually track Project 2 progress using the existing Kanban board.
- No independently edited Project 2 source changes or Project 2 manual test results have been reported yet.

Update this record after each feature: identify authored code, student source edits, decisions, setup actions and test evidence separately. Do not attribute assisted source code as independent student work or claim unperformed tests.

### Work log

| Date | Work | Evidence / status |
| --- | --- | --- |
| 2026-12-17 | Documentation stage | Approved; committed as 75bb1e4. |
| 2026-12-17 | Website foundation | Public pages implemented; lint/typecheck/build/HTTP checks pass on Node 25.2.1. Visual and Node 24 checks pending; feature review pending. |

## Website files explained

- src/app/page.tsx: homepage and clearly labeled illustrative answer totals, with no database reads.
- src/app/globals.css: shared palette, spacing, responsive layouts, focus/skip-link and reduced-motion styles.
- src/app/layout.tsx: shared document structure, metadata and skip link.
- src/components/classroom/brand.tsx: reusable home link and navigation.
- src/components/classroom/entry-preview.tsx: honest unavailable state shared by the host and student entry pages.
- src/app/login/page.tsx and src/app/join/page.tsx: named routes and metadata for those entry states.
- src/app/not-found.tsx: accessible recovery for unknown routes.
- src/lib/supabase: existing typed client creation and public-key validation patterns; not invoked by public pages.
- src/types/database.ts: existing shared profile shape; classroom tables will be added with migrations.

The sample chart is illustrative only. No active session, participant count or persisted answer is implied.
