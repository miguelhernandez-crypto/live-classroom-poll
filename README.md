# Classroom Live

A real-time classroom quiz application for Miguel Hernandez’s Web Development final project (Project 2), built with Codex assistance.

- **Live website:** [live-classroom-poll.vercel.app](https://live-classroom-poll.vercel.app)
- **Student entry:** [Join a session](https://live-classroom-poll.vercel.app/join)
- **Source code:** [miguelhernandez-crypto/live-classroom-poll](https://github.com/miguelhernandez-crypto/live-classroom-poll)

## Current status

The application is deployed on Vercel. The deployed version currently connects to the isolated **classroom-test** Supabase project. Miguel reported completing the requested computer-host and phone-student game test on December 17, 2026. The original Kanban application and production database have not been changed.

The planned move to the original shared Supabase backend remains pending. It requires a verified restorable database backup, followed by the reviewed classroom migrations and shared-backend verification. The public deployment using classroom-test does not establish completion of that migration.

## Features

- Permanent registered hosts create and save multiple-choice quizzes with 2–6 choices and one correct answer per question.
- Hosts edit and reuse the same quiz for later classes. Historical revisions are preserved automatically so previous game questions and results remain accurate.
- Students join with a six-character code and nickname, without entering an email or password. Supabase creates their anonymous identity automatically.
- Clicking or tapping an answer submits it immediately and locks the choice, with saving and waiting feedback.
- Each round lasts up to 30 seconds and closes early when every joined student has answered. The correct answer is revealed after closure.
- Correct answers earn 500–1,000 points based on server-recorded response time; wrong or missing answers earn zero.
- Hosts advance to the next question after the round closes. Questions and answer counts update through Supabase Realtime without refreshing or timed network polling.
- Hosts see answer-count bars. Hosts and students see cumulative leaderboards after each round.
- The final podium reveals available winners in third, second, then first place, followed by the full rankings.
- Hosts can review completed sessions, scores, answer charts and individual responses in session history.
- Responsive light-mode screens include keyboard answer controls, visible focus, connection feedback and reduced-motion support.

## How to use

### Host

1. Open the [website](https://live-classroom-poll.vercel.app) and select **Host sign in**.
2. Sign in or register a permanent host account in the configured backend.
3. Create a quiz, add questions and choices, mark one correct answer per question, and save.
4. Select **Create live session** and share the code with students.
5. Start the game once students have joined. Keep the host tab open to advance questions and end the session.
6. Open **Session history** to review results, or edit and reuse the same quiz for the next class.

Accounts belong to the configured Supabase project. The current isolated deployment uses classroom-test accounts; original Kanban credentials are shared only after the planned shared-backend setup.

### Student

1. Open the [join page](https://live-classroom-poll.vercel.app/join) on a phone or computer.
2. Enter the session code and a nickname.
3. Wait for the host to start, then tap an answer once. There is no separate Submit button.
4. Wait for everyone to answer or for time to expire, then view the correct answer and leaderboard.

The Vercel website runs independently of the developer’s computer. Running a local Terminal server is unnecessary for online play.

## Technology and structure

Next.js App Router, React, strict TypeScript, Tailwind CSS, Node.js 24, Supabase Auth/PostgreSQL/Realtime, GitHub Actions and Vercel.

| Location | Purpose |
| --- | --- |
| `src/app` | Public, authentication, quiz editor, host session and history routes |
| `src/components/classroom` | Host/student screens, single-click answers, charts, leaderboard and podium |
| `src/actions/classroom` | Validated host quiz/session actions |
| `src/lib/classroom` | Session queries, synchronization, round timing and history aggregation |
| `src/lib/supabase` | Typed clients and separate host/student authentication storage |
| `src/types/database.ts` | Database and RPC types |
| `supabase/migrations` | Versioned compatibility, schema, authorization and gameplay migrations |
| `supabase/tests` | SQL regression scenarios |
| `tests` and `scripts` | Local unit checks and guarded integration diagnostics |

## Database and authorization

Six public application tables store quizzes, ordered questions, answer choices, sessions, participants and responses. Private tables store answer keys and round timing/scoring information.

Row-level security limits hosts to their own data and students to authorized session information. Narrow transactional RPCs handle writes and derive identity from the authenticated caller. Composite foreign keys prevent responses referencing unrelated sessions, questions or choices. A database unique constraint permits at most one response per participant/question.

Answer keys and unfinished-round scores remain private until closure. Server time controls answer deadlines and speed points. Same-answer retries are idempotent; changing a saved answer is denied. Host and student authentication use separate storage so joining as a student does not replace host credentials.

The score for a correct on-time answer is `round(1000 × (1 − elapsed_seconds / 60))`, clamped to 500–1,000 during the 30-second window. Earlier flat-scoring sessions retain their original scoring policy. Rankings sort by score, then cumulative correct-answer time, then join order/ID.

## Local setup

Use Node.js 24 (see `.nvmrc`). From the repository root:

```sh
npm ci
cp .env.example .env.local
```

Fill in the public configuration for a prepared Supabase backend:

```dotenv
NEXT_PUBLIC_SUPABASE_URL=https://your-project.supabase.co
NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY=sb_publishable_your-project-key
```

Keep `.env.local` untracked. The application uses a publishable key and caller authentication, never a service-role key. Restart/rebuild after changing public environment variables.

```sh
npm run build
npm start
```

Open [127.0.0.1:3001](http://127.0.0.1:3001). For development, use `npm run dev`. The scripts use webpack. Port 3001 keeps local classroom development separate from Kanban’s usual port 3000.

For an isolated database, follow [test setup instructions](supabase/test-setup/README.md). For shared production, follow [DEPLOYMENT.md](DEPLOYMENT.md): back up first and apply only the reviewed versioned migrations in order. Test baselines and install-and-test bundles are for the isolated project only.

## Validation evidence

| Check | Evidence |
| --- | --- |
| Local unit tests | 36 tests passed, covering validation, host access, synchronization, round clock, podium and history aggregation/pagination |
| Static checks and build | Lint, strict TypeScript and production webpack build passed during implementation |
| Node.js 24 CI | Miguel supplied a green GitHub Actions run for commit `67ce865` |
| Isolated SQL regressions | Miguel supplied PASS results for compatibility, original Kanban regressions and classroom installation/test bundles |
| Real-token integration | Miguel ran `npm run test:acceptance` and supplied complete PASS output: permissions, concurrent votes/host controls, Realtime recovery, actual deadline, scores, charts, rankings, history preservation and populated test Kanban regressions |
| Desktop browser checks | Miguel reported narrow Safari layout, keyboard answering and Wi-Fi reconnect checks complete |
| Public deployment | Vercel showed **Ready** for commit `3a47801`; the fix retained application Supabase modules in the deployment |
| Physical-device game | Miguel reported the requested computer-host/phone-student game test complete on December 17, 2026; exact phone/browser/network details were not recorded |

Integration and manual results above were executed/reported by Miguel; they are not claims of Codex remotely running those checks. QA identities and game fixtures remain in classroom-test. The acceptance script removes its synthetic Kanban board, keeps generated credentials/tokens only in memory, and refuses a non-test backend.

Run local checks with:

```sh
npm run lint
npm run typecheck
npm test
npm run build
```

`npm run test:acceptance` requires the local application running and classroom-test configured. It creates documented test accounts and game records; see [deployment notes](DEPLOYMENT.md) and [the implementation plan](PLAN.md) for scope and evidence.

## Contributions

**Miguel Hernandez** supplied requirements and preservation constraints; selected and reviewed features; configured the isolated Supabase project; ran SQL, API and browser acceptance checks; created the GitHub repository; pushed commits; configured Vercel; and reported the public two-device test complete. No independent student source-code edits have been reported.

**Codex** inspected the existing Kanban project read-only; prepared the architecture and documentation; adapted reusable authentication/client conventions with attribution to Project 1; implemented the application, migrations, security rules and tests; ran local checks; prepared CI/deployment configuration; and fixed the deployment exclusion issue. Miguel performed remote account setup, SQL execution, integration testing and publication actions.

The sibling Kanban repository, deployment and original production records were preserved. Earlier implementation decisions, reviews and superseded workflows are documented in [PLAN.md](PLAN.md) and Git history.

## Remaining delivery work and limitations

- Complete the backup, reviewed migration and verification steps before switching to the original shared production backend. See [DEPLOYMENT.md](DEPLOYMENT.md).
- Add final screenshots and any course-specific submission materials.
- Verify anonymous-sign-in limits and school-network WebSocket access for the intended class size (approximately 30 students).
- Voting is enforced per participant identity, not per physical person; clearing browser storage can create another anonymous identity.
- Disconnected joined students count toward the class until the round deadline. A late arrival does not reopen an early-closed round.
- CSV export, open-ended responses, word clouds and automated anonymous-account cleanup are outside the implemented scope.

See [AGENTS.md](AGENTS.md) for the development/database contract and [PLAN.md](PLAN.md) for the implementation record.
