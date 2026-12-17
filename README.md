# Live Classroom Poll and Quiz Tool

Project 2 for Miguel Hernandez's Web Development final: a planned real-time classroom quiz application built with Codex assistance.

**Current status:** requirements/documentation stage only. The application is not runnable or deployed. No database migrations, installs, live settings changes, or feature tests have been performed for Project 2. No feature commit has been created; documentation awaits student review.

- [Development instructions and database contract](AGENTS.md)
- [Implementation plan, task cards, testing, and deployment procedure](PLAN.md)
- GitHub repository: not created yet.
- Public classroom URL: not deployed yet.

## Intended behavior

Hosts reuse existing Supabase credentials, create persistent multiple-choice quizzes, share six-character codes, control questions, watch live bar-chart results, and review historical responses. Students join with a nickname and code without manual registration. Automatic anonymous Supabase identities enforce per-participant voting permissions. Supabase Realtime delivers updates without timed polling.

This is separate from the sibling Kanban application. The production backend will be shared, with six classroom-prefixed tables. Kanban tables and data must be preserved. Light mode is retained; timers, scoring/leaderboards, CSV, open-ended answers, and word clouds are excluded.

## Setup status and prerequisites

There are no package scripts or application source yet. Do not run npm install/build/dev in this directory at this stage. Foundation setup will use Node.js 24, Next.js App Router, strict TypeScript, Tailwind, and the existing Supabase browser/server client conventions.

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

Documentation checks passed: exactly the three intended files exist, all six schema entities are documented, all 16 task cards are present in order, README document links resolve, and text uses normalized newlines. Project 1's Git working tree remains clean. Application lint, typecheck, build, unit tests, SQL tests, ordinary-token security tests, and physical-device realtime acceptance are all pending. PLAN.md specifies the testing order and exact two-device scenario. Do not interpret planned checklists as completed verification.

## Contributions

### Codex

- Inspected Project 1 source/configuration/instructions/migrations/tests read-only.
- Drafted the implementation plan and architecture following the student's requirements.
- Created this README, AGENTS.md, and PLAN.md for the documentation stage.
- Has not yet implemented classroom application source, migrations, tests, or deployment.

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
| 2026-12-17 | Documentation stage | Three project documents created; review pending. No application or database changes. |
