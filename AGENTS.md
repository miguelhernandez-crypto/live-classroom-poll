# Live Classroom Poll and Quiz Tool — Development Instructions

## Authority and boundaries

This is Project 2. Follow PLAN.md and the user's current instructions. Project 1 is the sibling `kanban-board` application and must remain intact. Its repository, deployment, five tables, records, and policies are not implementation targets here. Track progress manually in Kanban; do not integrate the applications.

Use a separate repository and Vercel project. Reuse Next.js App Router, strict TypeScript, Tailwind, Node.js 24, Supabase Auth/PostgreSQL clients, and Project 1's readable server-action/RPC conventions. Copy selected reusable code with attribution; do not move files out of Project 1 or copy its secrets/generated output.

## Required behavior

- Permanent registered hosts manage only their own multiple-choice quizzes.
- Quizzes contain ordered questions and answer choices and persist in PostgreSQL.
- Hosts create a lobby with a unique six-character code, start, advance, and end sessions.
- Students enter a code and nickname without email, password, or signup. Use automatic anonymous Supabase identities and a separate browser-only client/storage key so student login cannot replace host cookies.
- Students automatically receive the current question; clicking an answer submits it immediately and locks choices. No separate Submit button in the normal flow. Show saving then saved/waiting feedback; an uncertain network request may retry only the same answer. Enforce at most one response per participant/question in PostgreSQL.
- Use Supabase Realtime Postgres Changes for question transitions and live host counts. No timed polling or required refreshes.
- Persist sessions, participants, responses, and accurate historical question wording.
- Provide separate responsive host/student interfaces, large accessible answer controls, confirmation/error states, and labeled live bars with numeric counts.
- Retain light mode. Project 1 has no dark mode to reuse.
- User scope update (2026-12-17): each question has exactly one correct answer before hosting; shared rounds close at 30 seconds or when all joined students answer. New games award speed-based 500–1,000 points for correct on-time responses, zero for wrong/missing. Formula: round(1000 * (1 - elapsed_seconds / 60)), clamped to 500–1000 within the 30-second window. The host advances only after closure. Show cumulative score, ranked nickname/score leaderboards after each round, and final podium revealing third, second, first at two-second intervals. Retain original flat scoring for older sessions. No CSV export, open-ended answers, or word clouds requested.
- Keep answer keys in private storage without student table grants/publication. A student snapshot reveals the current correct choice only after server-confirmed round closure; votes and next/end enforce that deadline in the database. Browser countdown ticks are local display only, with a single snapshot read on expiry and Realtime for host transitions. Clock changes/refreshes must not restart the round.

## Schema contract

Keep six public prefixed application tables, plus private answer-key and round-history tables for the approved timed/scored scope; never reset the shared database:

| Table | Required fields and relationships |
| --- | --- |
| classroom_quizzes | UUID id PK; owner_id FK public.users(id), deletion restricted; title; created_at; updated_at; positive version; nullable locked_at; library_id self-FK to stable root; archived flag (one visible head per library) |
| classroom_questions | UUID id PK; quiz_id FK quizzes; prompt; nonnegative position unique within quiz |
| classroom_answer_choices | UUID id PK; question_id FK questions; label; nonnegative position unique within question |
| classroom_sessions | UUID id PK; quiz_id FK quizzes; globally unique join_code; status lobby/live/ended; nullable current_question_id; revision; created_at; nullable started_at/ended_at |
| classroom_participants | UUID id PK; session_id FK sessions; auth_user_id FK auth.users, nullable on administrative identity deletion; nickname; joined_at |
| classroom_responses | UUID id PK; session_id; quiz_id; participant_id; question_id; choice_id; submitted_at; unique(participant_id, question_id) |

Use composite foreign keys to ensure current question belongs to session quiz; response session and question share quiz; participant belongs to response session; choice belongs to response question. Add matching composite unique keys. Require unique identity per session and case-insensitive trimmed nickname per session. Allow only one lobby/live session per quiz via a partial unique index. Index FK/read paths.

Private additions: classroom_answer_keys maps question_id to its correct choice using a same-question composite FK. classroom_rounds stores session/question, authoritative start/deadline (exactly 30 seconds) and a versioned flat/speed scoring policy plus nullable early-closure timestamp; only controlled functions access these tables. No student raw answer key/round-history grants. Legacy sessions remain untimed without fabricated answer keys or scores.

Use database-generated UUIDs and timestamptz timestamps. Trim plain-text inputs. Limits: title 1–100, prompt 1–1,000, choice label 1–300, nickname 1–40 characters; at most 50 questions; 2–6 choices per question before hosting. Incomplete drafts may be saved. Validate counts inside transactional RPCs and simple field rules with constraints.

User scope update: the host edits/reuses ONE visible quiz entry without managing copies. Freeze only the revision referenced by a session. On editing a hosted revision, save a fresh current revision under the same library_id and archive the prior one internally; preserve all prior session/question/choice/answer-key/response relationships. Library/editor URLs stay stable, archived revisions are omitted from the library, and session pages load their exact historical revision. Draft saves update the unhosted revision in place. Save/create acquire the stable library-root lock before the current revision lock; one active session is allowed across the library. Reject stale revision IDs/versions. Remove mandatory copy UI. No deletion UI in v1. Retain all session history; removing an anonymous Auth identity must not delete results.

## Authorization and shared Auth compatibility

Enable RLS on all new tables. Revoke raw writes; expose narrowly scoped classroom-prefixed RPCs. Require permanent, non-anonymous identity and ownership for host mutations. Derive student identity from auth.uid(), never caller-submitted identity or metadata.

Host reads: owned quizzes, sessions, participants, responses. Joined student reads: own session, current question/choices, own participant and responses. Deny other students' responses, future questions, unrelated sessions, and unjoined visitors. Approved leaderboard sharing exposes only participant ID, nickname, rank and completed-round points to the owner/joined students; never Auth identity or individual answers. Anonymous students must not gain Kanban access.

SECURITY DEFINER functions must qualify names, fix search_path, restrict execute grants, validate every permission/relationship, and use non-recursive RLS helpers. Avoid trusting user-editable metadata. Use publishable key plus caller session only; no service-role key in the application. Never log credentials or tokens. Keep .env.local ignored.

The sole planned existing-function modification is private.sync_auth_profile: skip profile creation for authoritative anonymous Auth identities while preserving current permanent email-user behavior. Test this against an isolated Project 1 prerequisite schema before enabling anonymous sign-ins on the shared backend. Do not alter Project 1 tables or relax its policies.

## Transaction and realtime invariants

Generate server-side cryptographically random codes from ABCDEFGHJKLMNPQRSTUVWXYZ23456789. Enforce exactly six characters and database uniqueness; retry collisions at most five times. Normalize join input. Never reuse historical codes.

State progression: lobby -> live -> ended. No backward navigation/reopening. Persist active question and revision. Start/advance/end require expected revision. Vote and lifecycle functions use the same session-row lock. Only accept new votes for a live session's current question and, for timed games, strictly before its server deadline. Host next/end wait until the deadline or persisted all-answered closure. Joining, votes and transitions share the session lock. A late arrival cannot reopen an early-closed round. Disconnected joined students count until deadline; an empty lobby does not instantly close. Same-answer retry returns existing confirmation; different-answer retry fails. Students cannot edit/delete votes. Quiz saves use expected-version checks to prevent lost updates.

Subscribe before loading snapshots, buffer events, merge records by ID, and apply revisions monotonically. Reload one authoritative snapshot after reconnect; never use recurring polling. Reject outdated question fetch results. Clean up subscriptions on unmount. Show connection state; disable voting when active state is untrusted. Publish only required new tables, not Kanban tables. Treat filters as optimization, never authorization.

## Development workflow

1. Implement PLAN.md cards in order, one feature at a time.
2. Show changes, explain major files/functions, and report checks for student review. Resolve feedback before committing that feature and advancing. User instructions may revise this review cadence.
3. Commit each reviewed working feature with its planned message. Do not invent historical commits or author attribution.
4. Use small named functions, strict types, accessible HTML, plain text, and minimal dependencies. No chart library is needed for simple bars.
5. Keep migrations versioned and additive. Never rerun Project 1 initial migrations on the existing backend. Use synthetic fixtures and isolated backend for destructive/concurrency tests.
6. Run targeted checks after every phase and lint/typecheck/build for application changes once available. Security checks must include ordinary user JWT/API calls, not just privileged SQL simulations.
7. Keep PLAN.md status and README contribution/test evidence truthful. Distinguish automated results, manual student reports, and pending checks.
8. Public deployment and shared-backend changes come only after isolated verification, a restorable baseline/backup, and the applicable stage review.

## Acceptance and known limitations

Complete owner/outsider/guest security, concurrent voting, stale controls, reconnect recovery, persistence, desktop/mobile, keyboard, and deployed two-device testing. Regression-check Project 1 profiles, login, boards, cards, membership and authorization.

One vote means per participant identity, not provably per physical person. Clearing browser storage can create another identity. Existing host credentials work on both sites but separate domains require separate login. Initial capacity target is approximately 30 students; verify actual anonymous-signin limits and school-network WebSocket access before deployment. Anonymous identity cleanup is not part of v1.
