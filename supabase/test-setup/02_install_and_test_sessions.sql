-- TEST PROJECT ONLY: classroom-test. Install + test session feature in ONE query.
-- Generated from 202612170004_session_lifecycle.sql and session_lifecycle.sql.
-- Validate in classroom-test first. Quiz/session mutations share parent locks.
begin;

create function public.classroom_create_session(target_quiz uuid, session_code text, expected_quiz_version integer)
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
  insert into public.classroom_sessions(quiz_id, join_code)
  values (target_quiz, session_code) returning id into session_id;
  update public.classroom_quizzes set locked_at = coalesce(locked_at, clock_timestamp()), updated_at = clock_timestamp()
  where id = target_quiz;
  return session_id;
end;
$$;

-- Private common implementation; only the three fixed public operations expose it.
create function private.classroom_transition_session(target_session uuid, expected_revision integer, operation text)
returns integer language plpgsql security definer set search_path = ''
as $$
declare
  session_row public.classroom_sessions%rowtype;
  next_question uuid;
  new_revision integer;
begin
  if not private.classroom_owns_session(target_session) then
    raise exception 'Session unavailable or permission denied' using errcode = '42501';
  end if;
  -- The vote RPC added later must acquire this same session lock.
  select * into session_row from public.classroom_sessions where id = target_session for update;
  if expected_revision is null or expected_revision <> session_row.revision then
    raise exception 'Session changed; reload its current state' using errcode = '40001';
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
  return new_revision;
end;
$$;

create function public.classroom_start_session(target_session uuid, expected_revision integer)
returns integer language sql security definer set search_path = ''
as $$ select private.classroom_transition_session(target_session, expected_revision, 'start'); $$;
create function public.classroom_advance_session(target_session uuid, expected_revision integer)
returns integer language sql security definer set search_path = ''
as $$ select private.classroom_transition_session(target_session, expected_revision, 'next'); $$;
create function public.classroom_end_session(target_session uuid, expected_revision integer)
returns integer language sql security definer set search_path = ''
as $$ select private.classroom_transition_session(target_session, expected_revision, 'end'); $$;

create function public.classroom_copy_quiz(target_quiz uuid)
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
  end loop;
  return copied_quiz;
end;
$$;

revoke all on function private.classroom_transition_session(uuid, integer, text) from public, anon, authenticated;
revoke all on function public.classroom_create_session(uuid, text, integer) from public, anon, authenticated;
revoke all on function public.classroom_start_session(uuid, integer) from public, anon, authenticated;
revoke all on function public.classroom_advance_session(uuid, integer) from public, anon, authenticated;
revoke all on function public.classroom_end_session(uuid, integer) from public, anon, authenticated;
revoke all on function public.classroom_copy_quiz(uuid) from public, anon, authenticated;
grant execute on function public.classroom_create_session(uuid, text, integer) to authenticated;
grant execute on function public.classroom_start_session(uuid, integer) to authenticated;
grant execute on function public.classroom_advance_session(uuid, integer) to authenticated;
grant execute on function public.classroom_end_session(uuid, integer) to authenticated;
grant execute on function public.classroom_copy_quiz(uuid) to authenticated;
notify pgrst, 'reload schema';
savepoint classroom_session_fixtures;
-- classroom-test only; requires 202612170004_session_lifecycle.sql.
insert into auth.users(id, email, is_anonymous, raw_user_meta_data) values
  ('00000000-0000-4000-8000-00000000fa01', 'session-owner@example.invalid', false, '{"name":"Session Owner"}'),
  ('00000000-0000-4000-8000-00000000fa02', 'session-outsider@example.invalid', false, '{"name":"Other Host"}'),
  ('00000000-0000-4000-8000-00000000fa03', null, true, '{"role":"host"}');
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fa01', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-00000000fa01","role":"authenticated","is_anonymous":false}', true);
select set_config('classroom.test.session_quiz', public.classroom_save_quiz(
  '{"title":"Session quiz","questions":[{"prompt":"First question","choices":["A","B"]},{"prompt":"Second question","choices":["C","D"]}]}'
) ->> 'id', true);
select set_config('classroom.test.empty_quiz', public.classroom_save_quiz('{"title":"Empty draft","questions":[] }') ->> 'id', true);
select set_config('classroom.test.collision_quiz', public.classroom_save_quiz('{"title":"Other quiz","questions":[{"prompt":"Q","choices":["A","B"]}]}') ->> 'id', true);

do $$ begin
  begin
    perform public.classroom_create_session(current_setting('classroom.test.empty_quiz')::uuid, 'JKL456', 1);
    raise exception using errcode = 'XX000', message = 'FAIL: empty draft hosted';
  exception when invalid_parameter_value then null; end;
  begin
    perform public.classroom_create_session(current_setting('classroom.test.session_quiz')::uuid, 'PQR234', 99);
    raise exception using errcode = 'XX000', message = 'FAIL: stale quiz hosted';
  exception when serialization_failure then null; end;
  begin
    perform public.classroom_create_session(current_setting('classroom.test.session_quiz')::uuid, 'ABCDE', 1);
    raise exception using errcode = 'XX000', message = 'FAIL: invalid join code accepted';
  exception when invalid_parameter_value then null; end;
end $$;

select set_config('classroom.test.session', public.classroom_create_session(current_setting('classroom.test.session_quiz')::uuid, 'PQR234', 1)::text, true);
do $$
declare target uuid := current_setting('classroom.test.session')::uuid;
begin
  if not exists (select 1 from public.classroom_sessions where id = target and status = 'lobby' and revision = 0
    and current_question_id is null and join_code = 'PQR234')
    or not exists (select 1 from public.classroom_quizzes where id = current_setting('classroom.test.session_quiz')::uuid and locked_at is not null) then
    raise exception 'FAIL: lobby state and frozen quiz';
  end if;
  if public.classroom_create_session(current_setting('classroom.test.session_quiz')::uuid, 'STU567', 1) <> target then
    raise exception 'FAIL: retry created a second active session';
  end if;
  begin
    perform public.classroom_create_session(current_setting('classroom.test.collision_quiz')::uuid, 'PQR234', 1);
    raise exception using errcode = 'XX000', message = 'FAIL: duplicate join code accepted';
  exception when unique_violation then null; end;
  if exists (select 1 from public.classroom_quizzes where id = current_setting('classroom.test.collision_quiz')::uuid and locked_at is not null) then
    raise exception 'FAIL: failed session creation froze another quiz';
  end if;
  begin
    perform public.classroom_save_quiz('{"title":"Rewrite history","questions":[]}', current_setting('classroom.test.session_quiz')::uuid, 1);
    raise exception using errcode = 'XX000', message = 'FAIL: hosted quiz editable';
  exception when object_not_in_prerequisite_state then null; end;
  if public.classroom_start_session(target, 0) <> 1 then raise exception 'FAIL: first revision'; end if;
  if not exists (select 1 from public.classroom_sessions s join public.classroom_questions q on q.id = s.current_question_id
    where s.id = target and s.status = 'live' and s.started_at is not null and q.position = 0) then
    raise exception 'FAIL: start activated wrong question';
  end if;
  begin
    perform public.classroom_advance_session(target, 0);
    raise exception using errcode = 'XX000', message = 'FAIL: stale host control accepted';
  exception when serialization_failure then null; end;
  if public.classroom_advance_session(target, 1) <> 2 then raise exception 'FAIL: next revision'; end if;
  if not exists (select 1 from public.classroom_sessions s join public.classroom_questions q on q.id = s.current_question_id
    where s.id = target and q.position = 1) then raise exception 'FAIL: next question order'; end if;
  begin
    perform public.classroom_advance_session(target, 2);
    raise exception using errcode = 'XX000', message = 'FAIL: advanced beyond last question';
  exception when object_not_in_prerequisite_state then null; end;
end;
$$;

select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fa02', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-00000000fa02","role":"authenticated","is_anonymous":false}', true);
do $$ begin
  begin
    perform public.classroom_end_session(current_setting('classroom.test.session')::uuid, 2);
    raise exception using errcode = 'XX000', message = 'FAIL: other host controlled session';
  exception when insufficient_privilege then null; end;
  begin
    perform public.classroom_create_session(current_setting('classroom.test.session_quiz')::uuid, 'VWX789', 1);
    raise exception using errcode = 'XX000', message = 'FAIL: other host hosted owned quiz';
  exception when insufficient_privilege then null; end;
  begin
    perform public.classroom_copy_quiz(current_setting('classroom.test.session_quiz')::uuid);
    raise exception using errcode = 'XX000', message = 'FAIL: other host copied owned quiz';
  exception when insufficient_privilege then null; end;
  begin
    perform private.classroom_transition_session(current_setting('classroom.test.session')::uuid, 2, 'end');
    raise exception using errcode = 'XX000', message = 'FAIL: private control helper directly executable';
  exception when insufficient_privilege then null; end;
end $$;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fa03', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-00000000fa03","role":"authenticated","is_anonymous":true}', true);
do $$ begin
  begin
    perform public.classroom_start_session(current_setting('classroom.test.session')::uuid, 2);
    raise exception using errcode = 'XX000', message = 'FAIL: guest controlled session';
  exception when insufficient_privilege then null; end;
end $$;

select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fa01', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-00000000fa01","role":"authenticated","is_anonymous":false}', true);
do $$
declare target uuid := current_setting('classroom.test.session')::uuid; copied uuid; another uuid;
begin
  if public.classroom_end_session(target, 2) <> 3 then raise exception 'FAIL: end revision'; end if;
  if not exists (select 1 from public.classroom_sessions where id = target and status = 'ended' and ended_at is not null) then
    raise exception 'FAIL: end state was not persisted';
  end if;
  begin
    perform public.classroom_start_session(target, 3);
    raise exception using errcode = 'XX000', message = 'FAIL: ended session reopened';
  exception when object_not_in_prerequisite_state then null; end;
  copied := public.classroom_copy_quiz(current_setting('classroom.test.session_quiz')::uuid);
  if not exists (select 1 from public.classroom_quizzes where id = copied and locked_at is null and version = 1 and title = 'Session quiz (copy)')
    or (select count(*) from public.classroom_questions where quiz_id = copied) <> 2
    or (select count(*) from public.classroom_answer_choices c join public.classroom_questions q on q.id = c.question_id where q.quiz_id = copied) <> 4 then
    raise exception 'FAIL: editable copy contents/state';
  end if;
  perform public.classroom_save_quiz('{"title":"Edited copy","questions":[]}', copied, 1);
  if (select count(*) from public.classroom_questions where quiz_id = current_setting('classroom.test.session_quiz')::uuid) <> 2 then
    raise exception 'FAIL: copy editing damaged historical questions';
  end if;
  another := public.classroom_create_session(current_setting('classroom.test.session_quiz')::uuid, 'VWX789', 1);
  if another = target then raise exception 'FAIL: old session reused'; end if;
  perform public.classroom_end_session(another, 0);
  if (select count(*) from public.classroom_sessions where quiz_id = current_setting('classroom.test.session_quiz')::uuid and status = 'ended') <> 2 then
    raise exception 'FAIL: history or lobby ending not preserved';
  end if;
end;
$$;
reset role;
set local role anon;
do $$ begin
  begin
    perform public.classroom_end_session(current_setting('classroom.test.session')::uuid, 3);
    raise exception using errcode = 'XX000', message = 'FAIL: logged-out session control';
  exception when insufficient_privilege then null; end;
end $$;
reset role;
rollback to savepoint classroom_session_fixtures;
release savepoint classroom_session_fixtures;
commit;
select 'PASS: session controls installed and tested; all test fixtures rolled back.' as result;
