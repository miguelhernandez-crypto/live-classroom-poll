-- Validate in classroom-test first. Adds classroom objects only.
-- Requires the test baseline/shared Kanban schema and compatibility migration.
begin;

create table public.classroom_quizzes (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.users(id) on delete restrict,
  title text not null check (char_length(btrim(title)) between 1 and 100),
  version integer not null default 1 check (version > 0),
  locked_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index classroom_quizzes_owner_index on public.classroom_quizzes(owner_id);

create table public.classroom_questions (
  id uuid primary key default gen_random_uuid(),
  quiz_id uuid not null references public.classroom_quizzes(id) on delete cascade,
  prompt text not null check (char_length(btrim(prompt)) between 1 and 1000),
  position integer not null check (position >= 0),
  unique (id, quiz_id),
  constraint classroom_questions_position_unique unique (quiz_id, position)
    deferrable initially immediate
);

create table public.classroom_answer_choices (
  id uuid primary key default gen_random_uuid(),
  question_id uuid not null references public.classroom_questions(id) on delete cascade,
  label text not null check (char_length(btrim(label)) between 1 and 300),
  position integer not null check (position >= 0),
  unique (id, question_id),
  constraint classroom_choices_position_unique unique (question_id, position)
    deferrable initially immediate
);

create table public.classroom_sessions (
  id uuid primary key default gen_random_uuid(),
  quiz_id uuid not null references public.classroom_quizzes(id) on delete restrict,
  join_code text not null unique check (join_code ~ '^[A-HJ-NP-Z2-9]{6}$'),
  status text not null default 'lobby' check (status in ('lobby', 'live', 'ended')),
  current_question_id uuid,
  revision integer not null default 0 check (revision >= 0),
  created_at timestamptz not null default now(),
  started_at timestamptz,
  ended_at timestamptz,
  unique (id, quiz_id),
  foreign key (current_question_id, quiz_id)
    references public.classroom_questions(id, quiz_id) on delete restrict,
  check (
    (status = 'lobby' and current_question_id is null and started_at is null and ended_at is null)
    or (status = 'live' and current_question_id is not null and started_at is not null and ended_at is null)
    or (status = 'ended' and ended_at is not null)
  ),
  check ((current_question_id is null) = (started_at is null)),
  check (started_at is null or started_at >= created_at),
  check (ended_at is null or ended_at >= coalesce(started_at, created_at))
);
create unique index classroom_sessions_one_active_quiz
  on public.classroom_sessions(quiz_id) where status in ('lobby', 'live');
create index classroom_sessions_history_index on public.classroom_sessions(quiz_id, created_at desc);
create index classroom_sessions_question_index on public.classroom_sessions(current_question_id, quiz_id);

create table public.classroom_participants (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null references public.classroom_sessions(id) on delete restrict,
  auth_user_id uuid references auth.users(id) on delete set null,
  nickname text not null check (nickname = btrim(nickname) and char_length(nickname) between 1 and 40),
  joined_at timestamptz not null default now(),
  unique (id, session_id),
  unique (session_id, auth_user_id)
);
create unique index classroom_participants_nickname_unique
  on public.classroom_participants(session_id, lower(nickname));
create index classroom_participants_identity_index on public.classroom_participants(auth_user_id);

create table public.classroom_responses (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null,
  quiz_id uuid not null,
  participant_id uuid not null,
  question_id uuid not null,
  choice_id uuid not null,
  submitted_at timestamptz not null default now(),
  constraint classroom_responses_one_vote unique (participant_id, question_id),
  foreign key (session_id, quiz_id)
    references public.classroom_sessions(id, quiz_id) on delete restrict,
  foreign key (question_id, quiz_id)
    references public.classroom_questions(id, quiz_id) on delete restrict,
  foreign key (participant_id, session_id)
    references public.classroom_participants(id, session_id) on delete restrict,
  foreign key (choice_id, question_id)
    references public.classroom_answer_choices(id, question_id) on delete restrict
);
create index classroom_responses_results_index on public.classroom_responses(session_id, question_id);
create index classroom_responses_question_index on public.classroom_responses(question_id, quiz_id);
create index classroom_responses_choice_index on public.classroom_responses(choice_id, question_id);

-- Definer helpers avoid recursive policies and verify permanent ownership
-- from provider Auth records, never a role supplied in editable metadata.
create function private.classroom_owns_quiz(target_quiz uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.classroom_quizzes q
    join auth.users u on u.id = q.owner_id
    where q.id = target_quiz and u.id = auth.uid()
      and u.is_anonymous is false and u.email is not null
  );
$$;

create function private.classroom_owns_session(target_session uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.classroom_sessions s
    where s.id = target_session and private.classroom_owns_quiz(s.quiz_id));
$$;

create function private.classroom_joined_session(target_session uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select auth.uid() is not null and exists (
    select 1 from public.classroom_participants p
    where p.session_id = target_session and p.auth_user_id = auth.uid()
  );
$$;

create function private.classroom_owns_participant(target_participant uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select auth.uid() is not null and exists (
    select 1 from public.classroom_participants p
    where p.id = target_participant and p.auth_user_id = auth.uid()
  );
$$;

create function private.classroom_can_read_question(target_question uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.classroom_questions q
    where q.id = target_question and private.classroom_owns_quiz(q.quiz_id))
  or exists (
    select 1 from public.classroom_sessions s
    where s.current_question_id = target_question and s.status = 'live'
      and private.classroom_joined_session(s.id)
  );
$$;

alter table public.classroom_quizzes enable row level security;
alter table public.classroom_questions enable row level security;
alter table public.classroom_answer_choices enable row level security;
alter table public.classroom_sessions enable row level security;
alter table public.classroom_participants enable row level security;
alter table public.classroom_responses enable row level security;

revoke all on public.classroom_quizzes, public.classroom_questions,
  public.classroom_answer_choices, public.classroom_sessions,
  public.classroom_participants, public.classroom_responses from public, anon, authenticated;
grant select on public.classroom_quizzes, public.classroom_questions,
  public.classroom_answer_choices, public.classroom_sessions,
  public.classroom_participants, public.classroom_responses to authenticated;

grant usage on schema private to authenticated;
revoke all on function private.classroom_owns_quiz(uuid) from public, anon, authenticated;
revoke all on function private.classroom_owns_session(uuid) from public, anon, authenticated;
revoke all on function private.classroom_joined_session(uuid) from public, anon, authenticated;
revoke all on function private.classroom_owns_participant(uuid) from public, anon, authenticated;
revoke all on function private.classroom_can_read_question(uuid) from public, anon, authenticated;
grant execute on function private.classroom_owns_quiz(uuid) to authenticated;
grant execute on function private.classroom_owns_session(uuid) to authenticated;
grant execute on function private.classroom_joined_session(uuid) to authenticated;
grant execute on function private.classroom_owns_participant(uuid) to authenticated;
grant execute on function private.classroom_can_read_question(uuid) to authenticated;

create policy classroom_quizzes_owner_read on public.classroom_quizzes
for select to authenticated using (private.classroom_owns_quiz(id));
create policy classroom_questions_authorized_read on public.classroom_questions
for select to authenticated using (private.classroom_can_read_question(id));
create policy classroom_choices_authorized_read on public.classroom_answer_choices
for select to authenticated using (private.classroom_can_read_question(question_id));
create policy classroom_sessions_authorized_read on public.classroom_sessions
for select to authenticated using (
  private.classroom_owns_quiz(quiz_id) or private.classroom_joined_session(id)
);
create policy classroom_participants_authorized_read on public.classroom_participants
for select to authenticated using (
  private.classroom_owns_session(session_id) or private.classroom_owns_participant(id)
);
create policy classroom_responses_authorized_read on public.classroom_responses
for select to authenticated using (
  private.classroom_owns_session(session_id) or private.classroom_owns_participant(participant_id)
);

-- No write RPC is introduced here. Later feature migrations add explicitly
-- authorized quiz/session/join/vote transactions; direct writes stay revoked.
notify pgrst, 'reload schema';
commit;
select 'PASS: six classroom tables, constraints and read policies installed; direct writes denied.' as result;
