# Live Classroom Poll and Quiz Tool

Project 2 for Miguel Hernandez's Web Development final: a real-time classroom quiz application in development built with Codex assistance.

**Current status:** public website foundation plus host authentication are implemented. Login/registration forms, local logout, a protected /host/quizzes page and anonymous-user guards are present. The student verified live login using existing Kanban credentials, persistence after refresh, logout/protected-route behavior and continued Kanban operation. The tool environment cannot resolve external hostnames, but the student-run Terminal diagnostic reached Supabase successfully. Student joining, quiz management, voting, realtime and history are still upcoming. No migrations, provider settings changes or deployment occurred. Documentation and website foundation were committed as 75bb1e4 and 8b790ad; authentication was accepted after student testing and is ready for its feature commit.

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

Authentication requires NEXT_PUBLIC_SUPABASE_URL and NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY. This local checkout now has those two public settings copied from Project 1 into ignored .env.local; no administrative keys were copied. For a fresh checkout, copy .env.example to .env.local and fill in the existing project URL/publishable key. Restart/rebuild after environment changes. Never commit .env.local. Host cookies use classroom-host-auth consistently in browser/server/proxy clients, isolating this application from Kanban even on the same localhost hostname. Student auth will use separate storage in its own feature. Existing hosts log in separately on the new domain. Keep the existing six-character password minimum and Confirm email OFF; no provider settings were changed.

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
- Implemented host authentication by adapting Project 1 validation, forms, logout and proxy code; added permanent-host guards, isolated host cookies, protected host layout and an empty quiz-space page.
- Added three host-access unit tests alongside six reused validation tests and a read-only Supabase diagnostic.
- Has not implemented quizzes, session logic, realtime, migrations or deployment.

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

Run npm run test:auth and npm run check:supabase alongside lint/typecheck/build. The diagnostic reads public configuration and checks provider settings/health without creating accounts or printing keys. In the current tool environment it fails with ENOTFOUND, even with network access requested. If sign-in cannot reach Supabase, try the diagnostic and run the website from your own Terminal; verify project status/URL and network DNS before changing any authentication settings. The student subsequently verified existing-account login, persistence after refresh, logout/protected-route behavior and Kanban operation using their own Terminal server. Live registration, expired-token recovery and anonymous-JWT integration rejection remain unverified. No automatic accounts were created for testing.
