-- TEST PROJECT ONLY. One atomic timed-game install plus rollback-only fixtures.
begin;
alter table public.classroom_sessions
 add column timed boolean not null default false,
 add column question_started_at timestamptz,
 add column question_deadline timestamptz,
 add constraint classroom_session_round_clock check (
   (question_started_at is null and question_deadline is null)
   or (question_started_at is not null and question_deadline = question_started_at + interval '30 seconds')
 );
-- Answer keys have no API table grants and are not in the Realtime publication.
create table private.classroom_answer_keys (
 question_id uuid primary key references public.classroom_questions(id) on delete cascade,
 choice_id uuid not null,
 foreign key (choice_id, question_id) references public.classroom_answer_choices(id, question_id) on delete cascade
);
create table private.classroom_rounds (
 session_id uuid not null references public.classroom_sessions(id) on delete restrict,
 question_id uuid not null references public.classroom_questions(id) on delete restrict,
 started_at timestamptz not null,
 deadline timestamptz not null,
 points_per_correct integer not null default 1000 check (points_per_correct = 1000),
 primary key (session_id, question_id),
 check (deadline = started_at + interval '30 seconds')
);
alter table private.classroom_answer_keys enable row level security;
alter table private.classroom_rounds enable row level security;
revoke all on private.classroom_answer_keys, private.classroom_rounds from public, anon, authenticated;

create or replace function public.classroom_save_quiz(
  quiz_payload jsonb, target_quiz uuid default null, expected_version integer default null
)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  saved_id uuid;
  saved_version integer;
  quiz_row public.classroom_quizzes%rowtype;
  question_data jsonb;
  choice_data jsonb;
  question_position integer;
  choice_position integer;
  saved_question_id uuid;
begin
  if not exists (select 1 from auth.users u join public.users p on p.id = u.id
    where u.id = auth.uid() and u.is_anonymous is false and u.email is not null) then
    raise exception 'A registered host account is required' using errcode = '42501';
  end if;
  if quiz_payload is null or jsonb_typeof(quiz_payload) is distinct from 'object' then
    raise exception 'Invalid quiz data' using errcode = '22023';
  end if;
  if jsonb_typeof(quiz_payload -> 'title') is distinct from 'string'
    or char_length(btrim(quiz_payload ->> 'title')) not between 1 and 100 then
    raise exception 'Quiz title must contain 1 to 100 characters' using errcode = '22023';
  end if;
  if jsonb_typeof(quiz_payload -> 'questions') is distinct from 'array' then
    raise exception 'Questions must be an array' using errcode = '22023';
  end if;
  if jsonb_array_length(quiz_payload -> 'questions') > 50 then
    raise exception 'A quiz supports at most 50 questions' using errcode = '22023';
  end if;
  -- Incomplete drafts are valid: zero questions/choices are allowed until hosting.
  for question_data in select value from jsonb_array_elements(quiz_payload -> 'questions') loop
    if jsonb_typeof(question_data) is distinct from 'object'
      or jsonb_typeof(question_data -> 'prompt') is distinct from 'string'
      or char_length(btrim(question_data ->> 'prompt')) not between 1 and 1000 then
      raise exception 'Each question needs a prompt of 1 to 1000 characters' using errcode = '22023';
    end if;
    if jsonb_typeof(question_data -> 'choices') is distinct from 'array' then
      raise exception 'Choices must be an array' using errcode = '22023';
    end if;
    if jsonb_array_length(question_data -> 'choices') > 6 then
      raise exception 'A question supports at most 6 choices' using errcode = '22023';
    end if;
    if question_data ? 'correctIndex' and question_data->'correctIndex' <> 'null'::jsonb then
      if jsonb_typeof(question_data->'correctIndex') is distinct from 'number'
        or (question_data->>'correctIndex') !~ '^[0-5]$' then
        raise exception 'Select one valid correct answer' using errcode = '22023';
      end if;
      if (question_data->>'correctIndex')::integer >= jsonb_array_length(question_data->'choices') then
        raise exception 'Correct answer must be one of the choices' using errcode = '22023';
      end if;
    end if;
    for choice_data in select value from jsonb_array_elements(question_data -> 'choices') loop
      if jsonb_typeof(choice_data) is distinct from 'string'
        or char_length(btrim(choice_data #>> '{}')) not between 1 and 300 then
        raise exception 'Each choice needs text of 1 to 300 characters' using errcode = '22023';
      end if;
    end loop;
  end loop;

  if target_quiz is null then
    if expected_version is not null then
      raise exception 'New quiz cannot have an expected version' using errcode = '22023';
    end if;
    insert into public.classroom_quizzes(owner_id, title)
    values (auth.uid(), btrim(quiz_payload ->> 'title'))
    returning id, version into saved_id, saved_version;
  else
    -- Future session creation takes this same quiz lock before freezing content.
    select * into quiz_row from public.classroom_quizzes where id = target_quiz for update;
    if not found or quiz_row.owner_id <> auth.uid() then
      raise exception 'Quiz unavailable or permission denied' using errcode = '42501';
    end if;
    if quiz_row.locked_at is not null or exists (
      select 1 from public.classroom_sessions where quiz_id = target_quiz
    ) then
      raise exception 'Hosted quiz content is locked' using errcode = '55000';
    end if;
    if expected_version is null or expected_version <> quiz_row.version then
      raise exception 'Quiz changed since you opened it' using errcode = '40001';
    end if;
    update public.classroom_quizzes set title = btrim(quiz_payload ->> 'title'),
      version = version + 1, updated_at = clock_timestamp()
    where id = target_quiz returning id, version into saved_id, saved_version;
    -- Drafts have no sessions/responses. Replace ordered content atomically.
    delete from public.classroom_questions where quiz_id = saved_id;
  end if;

  for question_data, question_position in
    select value, (ordinality - 1)::integer
    from jsonb_array_elements(quiz_payload -> 'questions') with ordinality
  loop
    insert into public.classroom_questions(quiz_id, prompt, position)
    values (saved_id, btrim(question_data ->> 'prompt'), question_position)
    returning id into saved_question_id;
    for choice_data, choice_position in
      select value, (ordinality - 1)::integer
      from jsonb_array_elements(question_data -> 'choices') with ordinality
    loop
      insert into public.classroom_answer_choices(question_id, label, position)
      values (saved_question_id, btrim(choice_data #>> '{}'), choice_position);
    end loop;
    if question_data ? 'correctIndex' and question_data->'correctIndex' <> 'null'::jsonb then
      insert into private.classroom_answer_keys(question_id, choice_id)
      select saved_question_id, c.id from public.classroom_answer_choices c
      where c.question_id = saved_question_id and c.position = (question_data->>'correctIndex')::integer;
    end if;
  end loop;
  return jsonb_build_object('id', saved_id, 'version', saved_version);
end;
$$;

create or replace function public.classroom_create_session(target_quiz uuid, session_code text, expected_quiz_version integer)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  quiz_row public.classroom_quizzes%rowtype;
  session_id uuid;
begin
  if not private.classroom_owns_quiz(target_quiz) then
    raise exception 'Quiz unavailable or permission denied' using errcode = '42501';
  end if;
  select * into quiz_row from public.classroom_quizzes where id = target_quiz for update;
  if expected_quiz_version is null or quiz_row.version <> expected_quiz_version then
    raise exception 'Quiz changed; reopen the saved quiz' using errcode = '40001';
  end if;
  select id into session_id from public.classroom_sessions
  where quiz_id = target_quiz and status in ('lobby', 'live');
  if found then return session_id; end if;
  if session_code is null or session_code !~ '^[A-HJ-NP-Z2-9]{6}$' then
    raise exception 'Invalid six-character join code' using errcode = '22023';
  end if;
  if not exists (select 1 from public.classroom_questions where quiz_id = target_quiz)
    or (select count(*) from public.classroom_questions where quiz_id = target_quiz) > 50
    or exists (
      select 1 from public.classroom_questions q
      left join public.classroom_answer_choices c on c.question_id = q.id
      where q.quiz_id = target_quiz group by q.id having count(c.id) not between 2 and 6
    ) then
    raise exception 'Hosting requires questions with two to six choices each' using errcode = '22023';
  end if;
  if exists (select 1 from public.classroom_questions q
    where q.quiz_id = target_quiz and not exists (select 1 from private.classroom_answer_keys k where k.question_id = q.id)) then
    raise exception 'Select one correct answer for every question before hosting' using errcode = '22023';
  end if;
  insert into public.classroom_sessions(quiz_id, join_code, timed)
  values (target_quiz, session_code, true) returning id into session_id;
  update public.classroom_quizzes set locked_at = coalesce(locked_at, clock_timestamp()), updated_at = clock_timestamp()
  where id = target_quiz;
  return session_id;
end;
$$;


create or replace function private.classroom_transition_session(target_session uuid, expected_revision integer, operation text)
returns integer language plpgsql security definer set search_path = ''
as $$
declare
  session_row public.classroom_sessions%rowtype;
  next_question uuid;
  new_revision integer;
  round_start timestamptz;
begin
  if not private.classroom_owns_session(target_session) then
    raise exception 'Session unavailable or permission denied' using errcode = '42501';
  end if;
  -- The vote RPC added later must acquire this same session lock.
  select * into session_row from public.classroom_sessions where id = target_session for update;
  if expected_revision is null or expected_revision <> session_row.revision then
    raise exception 'Session changed; reload its current state' using errcode = '40001';
  end if;
  if operation in ('next', 'end') and session_row.status = 'live' and session_row.timed
    and clock_timestamp() < session_row.question_deadline then
    raise exception 'Wait for the 30-second round to finish' using errcode = '55000';
  end if;
  if operation = 'start' then
    if session_row.status <> 'lobby' then
      raise exception 'Only a lobby can be started' using errcode = '55000';
    end if;
    select id into next_question from public.classroom_questions
    where quiz_id = session_row.quiz_id order by position limit 1;
    if not found then raise exception 'Session has no questions' using errcode = '55000'; end if;
    update public.classroom_sessions set status = 'live', current_question_id = next_question,
      started_at = clock_timestamp(), revision = revision + 1
    where id = target_session returning revision into new_revision;
  elsif operation = 'next' then
    if session_row.status <> 'live' then
      raise exception 'Only a live session can advance' using errcode = '55000';
    end if;
    select id into next_question from public.classroom_questions
    where quiz_id = session_row.quiz_id and position > (
      select position from public.classroom_questions where id = session_row.current_question_id
    ) order by position limit 1;
    if not found then raise exception 'Final question reached; end the session' using errcode = '55000'; end if;
    update public.classroom_sessions set current_question_id = next_question, revision = revision + 1
    where id = target_session returning revision into new_revision;
  elsif operation = 'end' then
    if session_row.status = 'ended' then return session_row.revision; end if;
    update public.classroom_sessions set status = 'ended', ended_at = clock_timestamp(), revision = revision + 1
    where id = target_session returning revision into new_revision;
  else
    raise exception 'Unknown session operation' using errcode = '22023';
  end if;
  if operation in ('start', 'next') and session_row.timed then
    round_start := clock_timestamp();
    insert into private.classroom_rounds(session_id, question_id, started_at, deadline)
    values (target_session, next_question, round_start, round_start + interval '30 seconds');
    update public.classroom_sessions set question_started_at = round_start,
      question_deadline = round_start + interval '30 seconds' where id = target_session;
  end if;
  return new_revision;
end;
$$;


create or replace function public.classroom_copy_quiz(target_quiz uuid)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  quiz_row public.classroom_quizzes%rowtype;
  question_row public.classroom_questions%rowtype;
  copied_quiz uuid;
  copied_question uuid;
begin
  if not private.classroom_owns_quiz(target_quiz) then
    raise exception 'Quiz unavailable or permission denied' using errcode = '42501';
  end if;
  select * into quiz_row from public.classroom_quizzes where id = target_quiz for update;
  insert into public.classroom_quizzes(owner_id, title)
  values (auth.uid(), left(quiz_row.title, 93) || ' (copy)') returning id into copied_quiz;
  for question_row in select * from public.classroom_questions where quiz_id = target_quiz order by position loop
    insert into public.classroom_questions(quiz_id, prompt, position)
    values (copied_quiz, question_row.prompt, question_row.position) returning id into copied_question;
    insert into public.classroom_answer_choices(question_id, label, position)
    select copied_question, label, position from public.classroom_answer_choices where question_id = question_row.id;
    insert into private.classroom_answer_keys(question_id, choice_id)
    select copied_question, copied_choice.id
    from private.classroom_answer_keys key
    join public.classroom_answer_choices original_choice on original_choice.id = key.choice_id
    join public.classroom_answer_choices copied_choice on copied_choice.question_id = copied_question and copied_choice.position = original_choice.position
    where key.question_id = question_row.id;
  end loop;
  return copied_quiz;
end;
$$;


create or replace function public.classroom_submit_vote(target_session uuid, target_question uuid, selected_choice uuid)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
 caller uuid := auth.uid();
 s public.classroom_sessions%rowtype;
 participant uuid;
 existing public.classroom_responses%rowtype;
 response_id uuid;
 vote_time timestamptz;
begin
 if caller is null or not exists (select 1 from auth.users where id = caller and is_anonymous is true) then
   raise exception using errcode = '42501', message = 'Student identity required.';
 end if;
 -- The same row lock is used by start/next/end/admission.
 select * into s from public.classroom_sessions where id = target_session for update;
 if not found then raise exception using errcode = '42501', message = 'Session unavailable.'; end if;
 select id into participant from public.classroom_participants where session_id = s.id and auth_user_id = caller;
 if participant is null then raise exception using errcode = '42501', message = 'Join this session first.'; end if;
 select * into existing from public.classroom_responses where participant_id = participant and question_id = target_question;
 if found then
   if existing.choice_id = selected_choice then return existing.id; end if;
   raise exception using errcode = '55000', message = 'Your answer is already saved and cannot be changed.';
 end if;
 if s.status <> 'live' or s.current_question_id is distinct from target_question then
   raise exception using errcode = '55000', message = 'This question is no longer accepting answers.';
 end if;
 vote_time := clock_timestamp();
 if s.timed and (s.question_deadline is null or vote_time >= s.question_deadline) then
   raise exception using errcode = '55000', message = 'Time is up. This round is closed.';
 end if;
 if not exists (select 1 from public.classroom_answer_choices where id = selected_choice and question_id = target_question) then
   raise exception using errcode = '22023', message = 'Choose an answer to the current question.';
 end if;
 insert into public.classroom_responses(session_id, quiz_id, participant_id, question_id, choice_id, submitted_at)
 values (s.id, s.quiz_id, participant, target_question, selected_choice, vote_time) returning id into response_id;
 return response_id;
end;
$$;

-- Only the permanent quiz owner can retrieve answer keys for editing.
create function public.classroom_quiz_answer_key(target_quiz uuid)
returns jsonb language sql stable security definer set search_path = ''
as $$
 select coalesce(jsonb_object_agg(k.question_id::text, k.choice_id::text), '{}'::jsonb)
 from private.classroom_answer_keys k join public.classroom_questions q on q.id = k.question_id
 where q.quiz_id = target_quiz and private.classroom_owns_quiz(target_quiz);
$$;

create or replace function public.classroom_student_snapshot(target_session uuid)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
 server_now timestamptz := clock_timestamp();
 result jsonb;
begin
 select jsonb_build_object(
   'session', to_jsonb(s), 'participant', to_jsonb(p), 'server_now', server_now,
   'round_closed', s.timed and s.question_deadline is not null and server_now >= s.question_deadline,
   'question', case when s.status = 'live' or (s.timed and s.status = 'ended') then to_jsonb(q) else null end,
   'choices', case when s.status = 'live' or (s.timed and s.status = 'ended') then coalesce((select jsonb_agg(to_jsonb(c) order by c.position)
       from public.classroom_answer_choices c where c.question_id = q.id), '[]'::jsonb) else '[]'::jsonb end,
   'response', (select to_jsonb(r) from public.classroom_responses r where r.participant_id = p.id and r.question_id = q.id),
   'correct_choice_id', case when s.timed and server_now >= s.question_deadline then k.choice_id else null end,
   'awarded_points', case when s.timed and server_now >= s.question_deadline then
       case when exists (select 1 from public.classroom_responses r where r.participant_id = p.id and r.question_id = q.id
          and r.choice_id = k.choice_id and r.submitted_at >= rd.started_at and r.submitted_at < rd.deadline) then rd.points_per_correct else 0 end else null end,
   'total_points', (select coalesce(sum(completed.points_per_correct), 0) from public.classroom_responses r
       join private.classroom_rounds completed on completed.session_id = r.session_id and completed.question_id = r.question_id
       join private.classroom_answer_keys answer on answer.question_id = r.question_id and answer.choice_id = r.choice_id
       where r.participant_id = p.id and completed.deadline <= server_now
       and r.submitted_at >= completed.started_at and r.submitted_at < completed.deadline)
 ) into result
 from public.classroom_sessions s
 join public.classroom_participants p on p.session_id = s.id and p.auth_user_id = auth.uid()
 join auth.users u on u.id = p.auth_user_id and u.is_anonymous is true
 left join public.classroom_questions q on q.id = s.current_question_id and q.quiz_id = s.quiz_id
 left join private.classroom_answer_keys k on k.question_id = q.id
 left join private.classroom_rounds rd on rd.session_id = s.id and rd.question_id = q.id
 where s.id = target_session;
 return result;
end;
$$;

create function public.classroom_host_round(target_session uuid)
returns jsonb language sql stable security definer set search_path = ''
as $$
 select jsonb_build_object('session', to_jsonb(s), 'server_now', clock_timestamp(),
   'round_closed', not s.timed or (s.question_deadline is not null and clock_timestamp() >= s.question_deadline),
   'correct_label', case when s.timed and clock_timestamp() >= s.question_deadline then c.label else null end)
 from public.classroom_sessions s
 left join private.classroom_answer_keys k on k.question_id = s.current_question_id
 left join public.classroom_answer_choices c on c.id = k.choice_id
 where s.id = target_session and private.classroom_owns_session(s.id);
$$;
revoke all on function public.classroom_quiz_answer_key(uuid) from public, anon, authenticated;
revoke all on function public.classroom_host_round(uuid) from public, anon, authenticated;
grant execute on function public.classroom_quiz_answer_key(uuid) to authenticated;
grant execute on function public.classroom_host_round(uuid) to authenticated;
savepoint classroom_timed_fixtures;
insert into auth.users(id, email, is_anonymous, raw_user_meta_data) values
 ('00000000-0000-4000-8000-00000000fd01', 'timed-host@example.invalid', false, '{"name":"Timed Host"}'),
 ('00000000-0000-4000-8000-00000000fd02', null, true, '{}'),
 ('00000000-0000-4000-8000-00000000fd03', null, true, '{}'),
 ('00000000-0000-4000-8000-00000000fd04', 'timed-outsider@example.invalid', false, '{"name":"Other Host"}');
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fd01', true);
select set_config('classroom.test.timed_quiz', public.classroom_save_quiz('{"title":"Timed scoring","questions":[{"prompt":"First?","choices":["Correct","Wrong"],"correctIndex":0},{"prompt":"Second?","choices":["Wrong","Correct"],"correctIndex":1}]}')->>'id', true);
select set_config('classroom.test.incomplete_key', public.classroom_save_quiz('{"title":"Missing answer key","questions":[{"prompt":"First?","choices":["A","B"]}]}')->>'id', true);
do $$ begin
 begin
  perform public.classroom_create_session(current_setting('classroom.test.incomplete_key')::uuid, 'ABC456', 1);
  raise exception using errcode = 'XX000', message = 'FAIL: hosted without correct answer';
 exception when invalid_parameter_value then null; end;
 begin
  perform public.classroom_save_quiz('{"title":"Invalid answer key","questions":[{"prompt":"First?","choices":["A","B"],"correctIndex":2}]}');
  raise exception using errcode = 'XX000', message = 'FAIL: invalid correct answer';
 exception when invalid_parameter_value then null; end;
 if (select count(*) from jsonb_each(public.classroom_quiz_answer_key(current_setting('classroom.test.timed_quiz')::uuid))) <> 2 then raise exception 'FAIL: host answer keys'; end if;
end $$;
select set_config('classroom.test.timed_session', public.classroom_create_session(current_setting('classroom.test.timed_quiz')::uuid, 'BCD567', 1)::text, true);
select set_config('classroom.test.timed_q1', (select id::text from public.classroom_questions where quiz_id = current_setting('classroom.test.timed_quiz')::uuid and position = 0), true);
select set_config('classroom.test.timed_q2', (select id::text from public.classroom_questions where quiz_id = current_setting('classroom.test.timed_quiz')::uuid and position = 1), true);
select set_config('classroom.test.timed_c1', (select id::text from public.classroom_answer_choices where question_id = current_setting('classroom.test.timed_q1')::uuid and position = 0), true);
select set_config('classroom.test.timed_wrong', (select id::text from public.classroom_answer_choices where question_id = current_setting('classroom.test.timed_q1')::uuid and position = 1), true);
select set_config('classroom.test.timed_c2', (select id::text from public.classroom_answer_choices where question_id = current_setting('classroom.test.timed_q2')::uuid and position = 1), true);
select public.classroom_start_session(current_setting('classroom.test.timed_session')::uuid, 0);
do $$ declare s public.classroom_sessions%rowtype; begin
 select * into s from public.classroom_sessions where id = current_setting('classroom.test.timed_session')::uuid;
 if not s.timed or s.question_deadline is null or s.question_deadline - s.question_started_at <> interval '30 seconds' then raise exception 'FAIL: 30-second server clock'; end if;
 begin
  perform public.classroom_advance_session(s.id, 1);
  raise exception using errcode = 'XX000', message = 'FAIL: early next question';
 exception when object_not_in_prerequisite_state then null; end;
 begin
  perform public.classroom_end_session(s.id, 1);
  raise exception using errcode = 'XX000', message = 'FAIL: early end';
 exception when object_not_in_prerequisite_state then null; end;
end $$;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fd02', true);
select public.classroom_join_session('BCD567', 'Correct student');
do $$ declare snap jsonb; begin
 if public.classroom_quiz_answer_key(current_setting('classroom.test.timed_quiz')::uuid) <> '{}'::jsonb then raise exception 'FAIL: student answer key leak'; end if;
 if public.classroom_host_round(current_setting('classroom.test.timed_session')::uuid) is not null then raise exception 'FAIL: host round leak'; end if;
 begin
  perform * from private.classroom_answer_keys;
  raise exception using errcode = 'XX000', message = 'FAIL: private answer key readable';
 exception when insufficient_privilege then null; end;
 snap := public.classroom_student_snapshot(current_setting('classroom.test.timed_session')::uuid);
 if snap->'correct_choice_id' <> 'null'::jsonb or snap->'awarded_points' <> 'null'::jsonb or (snap->>'total_points')::integer <> 0 then raise exception 'FAIL: early reveal'; end if;
end $$;
select set_config('classroom.test.timed_vote', public.classroom_submit_vote(current_setting('classroom.test.timed_session')::uuid, current_setting('classroom.test.timed_q1')::uuid, current_setting('classroom.test.timed_c1')::uuid)::text, true);
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fd03', true);
select public.classroom_join_session('BCD567', 'Wrong student');
select public.classroom_submit_vote(current_setting('classroom.test.timed_session')::uuid, current_setting('classroom.test.timed_q1')::uuid, current_setting('classroom.test.timed_wrong')::uuid);
reset role;
-- Shift the entire first round and its accepted responses into the past consistently.
update private.classroom_rounds set started_at = started_at - interval '31 seconds', deadline = deadline - interval '31 seconds'
 where session_id = current_setting('classroom.test.timed_session')::uuid;
update public.classroom_sessions set question_started_at = question_started_at - interval '31 seconds', question_deadline = question_deadline - interval '31 seconds'
 where id = current_setting('classroom.test.timed_session')::uuid;
update public.classroom_responses set submitted_at = submitted_at - interval '31 seconds' where session_id = current_setting('classroom.test.timed_session')::uuid;
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fd02', true);
do $$ declare snap jsonb; begin
 snap := public.classroom_student_snapshot(current_setting('classroom.test.timed_session')::uuid);
 if not (snap->>'round_closed')::boolean or snap->>'correct_choice_id' <> current_setting('classroom.test.timed_c1')
   or (snap->>'awarded_points')::integer <> 1000 or (snap->>'total_points')::integer <> 1000 then raise exception 'FAIL: correct reveal and score'; end if;
 if public.classroom_submit_vote(current_setting('classroom.test.timed_session')::uuid, current_setting('classroom.test.timed_q1')::uuid, current_setting('classroom.test.timed_c1')::uuid)::text <> current_setting('classroom.test.timed_vote') then raise exception 'FAIL: retry after deadline'; end if;
 if (public.classroom_student_snapshot(current_setting('classroom.test.timed_session')::uuid)->>'total_points')::integer <> 1000 then raise exception 'FAIL: duplicate points'; end if;
 begin
  perform public.classroom_submit_vote(current_setting('classroom.test.timed_session')::uuid, current_setting('classroom.test.timed_q1')::uuid, current_setting('classroom.test.timed_wrong')::uuid);
  raise exception using errcode = 'XX000', message = 'FAIL: answer changed after reveal';
 exception when object_not_in_prerequisite_state then null; end;
end $$;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fd03', true);
do $$ declare snap jsonb; begin
 snap := public.classroom_student_snapshot(current_setting('classroom.test.timed_session')::uuid);
 if (snap->>'awarded_points')::integer <> 0 or (snap->>'total_points')::integer <> 0 then raise exception 'FAIL: wrong answer score'; end if;
end $$;
-- A fresh late student can see the revealed answer but cannot submit a new vote.
reset role;
insert into auth.users(id, is_anonymous, raw_user_meta_data) values ('00000000-0000-4000-8000-00000000fd05', true, '{}');
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fd05', true);
select public.classroom_join_session('BCD567', 'Late student');
do $$ begin
 begin
  perform public.classroom_submit_vote(current_setting('classroom.test.timed_session')::uuid, current_setting('classroom.test.timed_q1')::uuid, current_setting('classroom.test.timed_c1')::uuid);
  raise exception using errcode = 'XX000', message = 'FAIL: vote after deadline';
 exception when object_not_in_prerequisite_state then null; end;
 if (public.classroom_student_snapshot(current_setting('classroom.test.timed_session')::uuid)->>'awarded_points')::integer <> 0 then raise exception 'FAIL: unanswered score'; end if;
end $$;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fd04', true);
do $$ begin
 if public.classroom_quiz_answer_key(current_setting('classroom.test.timed_quiz')::uuid) <> '{}'::jsonb then raise exception 'FAIL: outsider answer keys'; end if;
 if public.classroom_host_round(current_setting('classroom.test.timed_session')::uuid) is not null then raise exception 'FAIL: outsider host round'; end if;
end $$;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fd01', true);
do $$ begin
 if public.classroom_host_round(current_setting('classroom.test.timed_session')::uuid)->>'correct_label' <> 'Correct' then raise exception 'FAIL: host reveal'; end if;
end $$;
select public.classroom_advance_session(current_setting('classroom.test.timed_session')::uuid, 1);
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fd02', true);
do $$ declare snap jsonb; begin
 snap := public.classroom_student_snapshot(current_setting('classroom.test.timed_session')::uuid);
 if snap->'question'->>'id' <> current_setting('classroom.test.timed_q2') or snap->'correct_choice_id' <> 'null'::jsonb
   or (snap->>'total_points')::integer <> 1000 or (snap->>'round_closed')::boolean then raise exception 'FAIL: next round reset and score preservation'; end if;
end $$;
select public.classroom_submit_vote(current_setting('classroom.test.timed_session')::uuid, current_setting('classroom.test.timed_q2')::uuid, current_setting('classroom.test.timed_c2')::uuid);
reset role;
update private.classroom_rounds set started_at = started_at - interval '31 seconds', deadline = deadline - interval '31 seconds'
 where session_id = current_setting('classroom.test.timed_session')::uuid and question_id = current_setting('classroom.test.timed_q2')::uuid;
update public.classroom_sessions set question_started_at = question_started_at - interval '31 seconds', question_deadline = question_deadline - interval '31 seconds'
 where id = current_setting('classroom.test.timed_session')::uuid;
update public.classroom_responses set submitted_at = submitted_at - interval '31 seconds'
 where session_id = current_setting('classroom.test.timed_session')::uuid and question_id = current_setting('classroom.test.timed_q2')::uuid;
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fd01', true);
select public.classroom_end_session(current_setting('classroom.test.timed_session')::uuid, 2);
select set_config('classroom.test.timed_copy', public.classroom_copy_quiz(current_setting('classroom.test.timed_quiz')::uuid)::text, true);
do $$ begin
 if (select count(*) from jsonb_each(public.classroom_quiz_answer_key(current_setting('classroom.test.timed_copy')::uuid))) <> 2 then raise exception 'FAIL: copied answer keys'; end if;
end $$;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fd02', true);
do $$ declare snap jsonb; begin
 snap := public.classroom_student_snapshot(current_setting('classroom.test.timed_session')::uuid);
 if snap->'session'->>'status' <> 'ended' or (snap->>'total_points')::integer <> 2000 then raise exception 'FAIL: persisted final score'; end if;
end $$;
reset role;
set local role anon;
do $$ begin
 begin
  perform public.classroom_quiz_answer_key(current_setting('classroom.test.timed_quiz')::uuid);
  raise exception using errcode = 'XX000', message = 'FAIL: logged-out answer key access';
 exception when insufficient_privilege then null; end;
end $$;
reset role;
rollback to savepoint classroom_timed_fixtures;
release savepoint classroom_timed_fixtures;
notify pgrst, 'reload schema';
commit;
select 'PASS: 30-second rounds, correct answers and points installed and tested; all test fixtures rolled back.' as result;
