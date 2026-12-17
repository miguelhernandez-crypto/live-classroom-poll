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
commit;
select 'PASS: host session lifecycle and editable quiz copying installed.' as result;
