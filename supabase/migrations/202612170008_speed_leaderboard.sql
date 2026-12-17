-- Speed scores, all-answered closure and authorized leaderboards. Test project first.
begin;
alter table public.classroom_sessions
 add column scoring_mode text not null default 'flat' check (scoring_mode in ('flat', 'speed')),
 add column question_closed_at timestamptz,
 add constraint classroom_session_early_close check (question_closed_at is null or
   (timed and question_closed_at >= question_started_at and question_closed_at <= question_deadline));
alter table private.classroom_rounds
 add column scoring_mode text not null default 'flat' check (scoring_mode in ('flat', 'speed')),
 add column closed_at timestamptz,
 add constraint classroom_round_early_close check (closed_at is null or (closed_at >= started_at and closed_at <= deadline));

create function private.classroom_speed_points(start_time timestamptz, end_time timestamptz, accepted_time timestamptz)
returns integer language sql immutable set search_path = ''
as $$
 select case when accepted_time >= start_time and accepted_time < end_time and end_time > start_time then
   greatest(500, least(1000, round(1000 * (1 - 0.5 * extract(epoch from (accepted_time - start_time)) /
     nullif(extract(epoch from (end_time - start_time)), 0)))::integer)) else 0 end;
$$;
create function private.classroom_response_points(target_response uuid)
returns integer language sql stable security definer set search_path = ''
as $$
 select case when rd.scoring_mode = 'speed' then private.classroom_speed_points(rd.started_at, rd.deadline, r.submitted_at)
   else rd.points_per_correct end
 from public.classroom_responses r
 join private.classroom_answer_keys k on k.question_id = r.question_id and k.choice_id = r.choice_id
 join private.classroom_rounds rd on rd.session_id = r.session_id and rd.question_id = r.question_id
 where r.id = target_response and r.submitted_at >= rd.started_at and r.submitted_at < rd.deadline;
$$;

-- Only nickname, rank and completed-round score are shared; no identity or individual answers.
create function private.classroom_rankings(target_session uuid, as_of timestamptz)
returns jsonb language sql stable security definer set search_path = ''
as $$
 with totals as (
   select p.id, p.nickname, p.joined_at,
     coalesce(sum(coalesce(private.classroom_response_points(r.id), 0)), 0)::integer as points,
     coalesce(sum(case when private.classroom_response_points(r.id) > 0 then
       extract(epoch from (r.submitted_at - rd.started_at)) else 0 end), 0) as correct_seconds
   from public.classroom_participants p
   left join public.classroom_responses r on r.participant_id = p.id
     and exists (select 1 from private.classroom_rounds completed where completed.session_id = r.session_id
       and completed.question_id = r.question_id and coalesce(completed.closed_at, completed.deadline) <= as_of)
   left join private.classroom_rounds rd on rd.session_id = r.session_id and rd.question_id = r.question_id
   where p.session_id = target_session
     and (private.classroom_owns_session(target_session) or private.classroom_joined_session(target_session))
   group by p.id, p.nickname, p.joined_at
 ), ranked as (
   select id as participant_id, nickname, points,
     row_number() over (order by points desc, correct_seconds asc, joined_at asc, id asc)::integer as rank
   from totals
 ) select coalesce(jsonb_agg(to_jsonb(ranked) order by rank), '[]'::jsonb) from ranked;
$$;
revoke all on function private.classroom_speed_points(timestamptz, timestamptz, timestamptz) from public, anon, authenticated;
revoke all on function private.classroom_response_points(uuid) from public, anon, authenticated;
revoke all on function private.classroom_rankings(uuid, timestamptz) from public, anon, authenticated;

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
  insert into public.classroom_sessions(quiz_id, join_code, timed, scoring_mode)
  values (target_quiz, session_code, true, 'speed') returning id into session_id;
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
    and session_row.question_closed_at is null and clock_timestamp() < session_row.question_deadline then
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
    insert into private.classroom_rounds(session_id, question_id, started_at, deadline, scoring_mode)
    values (target_session, next_question, round_start, round_start + interval '30 seconds', session_row.scoring_mode);
    update public.classroom_sessions set question_started_at = round_start,
      question_closed_at = null, question_deadline = round_start + interval '30 seconds' where id = target_session;
  end if;
  return new_revision;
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
 if s.timed and (s.question_closed_at is not null or s.question_deadline is null or vote_time >= s.question_deadline) then
   raise exception using errcode = '55000', message = 'Time is up. This round is closed.';
 end if;
 if not exists (select 1 from public.classroom_answer_choices where id = selected_choice and question_id = target_question) then
   raise exception using errcode = '22023', message = 'Choose an answer to the current question.';
 end if;
 insert into public.classroom_responses(session_id, quiz_id, participant_id, question_id, choice_id, submitted_at)
 values (s.id, s.quiz_id, participant, target_question, selected_choice, vote_time) returning id into response_id;
 -- The session lock serializes joining, final answers and host transitions.
 if s.timed and not exists (
   select 1 from public.classroom_participants p where p.session_id = s.id
   and not exists (select 1 from public.classroom_responses answered
     where answered.participant_id = p.id and answered.question_id = target_question)
 ) then
   update private.classroom_rounds set closed_at = vote_time
     where session_id = s.id and question_id = target_question and closed_at is null;
   update public.classroom_sessions set question_closed_at = vote_time, revision = revision + 1 where id = s.id;
 end if;
 return response_id;
end;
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
   'round_closed', s.timed and s.question_deadline is not null and server_now >= coalesce(s.question_closed_at, s.question_deadline),
   'question', case when s.status = 'live' or (s.timed and s.status = 'ended') then to_jsonb(q) else null end,
   'choices', case when s.status = 'live' or (s.timed and s.status = 'ended') then coalesce((select jsonb_agg(to_jsonb(c) order by c.position)
       from public.classroom_answer_choices c where c.question_id = q.id), '[]'::jsonb) else '[]'::jsonb end,
   'response', (select to_jsonb(r) from public.classroom_responses r where r.participant_id = p.id and r.question_id = q.id),
   'correct_choice_id', case when s.timed and server_now >= coalesce(s.question_closed_at, s.question_deadline) then k.choice_id else null end,
   'awarded_points', case when s.timed and server_now >= coalesce(s.question_closed_at, s.question_deadline) then
      coalesce((select private.classroom_response_points(r.id) from public.classroom_responses r
        where r.participant_id = p.id and r.question_id = q.id), 0) else null end,
   'total_points', (select coalesce(sum(coalesce(private.classroom_response_points(r.id), 0)), 0)
      from public.classroom_responses r join private.classroom_rounds completed
        on completed.session_id = r.session_id and completed.question_id = r.question_id
      where r.participant_id = p.id and coalesce(completed.closed_at, completed.deadline) <= server_now),
   'leaderboard', case when s.status = 'ended' or (s.timed and server_now >= coalesce(s.question_closed_at, s.question_deadline))
      then private.classroom_rankings(s.id, server_now) else '[]'::jsonb end,
   'close_reason', case when s.question_closed_at is not null then 'all_answered'
      when s.timed and server_now >= s.question_deadline then 'time_up' else null end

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
create or replace function public.classroom_host_round(target_session uuid)
returns jsonb language sql stable security definer set search_path = ''
as $$
 select jsonb_build_object('session', to_jsonb(s), 'server_now', clock_timestamp(),
   'round_closed', not s.timed or (s.question_deadline is not null and clock_timestamp() >= coalesce(s.question_closed_at, s.question_deadline)),
   'close_reason', case when s.question_closed_at is not null then 'all_answered'
      when s.timed and clock_timestamp() >= s.question_deadline then 'time_up' else null end,
   'correct_label', case when s.timed and clock_timestamp() >= coalesce(s.question_closed_at, s.question_deadline) then c.label else null end,
   'participant_count', (select count(*) from public.classroom_participants p where p.session_id = s.id),
   'answer_count', (select count(*) from public.classroom_responses r where r.session_id = s.id and r.question_id = s.current_question_id),
   'leaderboard', case when s.status = 'ended' or (s.timed and clock_timestamp() >= coalesce(s.question_closed_at, s.question_deadline))
      then private.classroom_rankings(s.id, clock_timestamp()) else '[]'::jsonb end)
 from public.classroom_sessions s
 left join private.classroom_answer_keys k on k.question_id = s.current_question_id
 left join public.classroom_answer_choices c on c.id = k.choice_id
 where s.id = target_session and private.classroom_owns_session(s.id);
$$;

create or replace function public.classroom_join_session(session_code text, student_nickname text)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  caller uuid := auth.uid();
  target public.classroom_sessions%rowtype;
  existing uuid;
  normalized_code text := upper(btrim(session_code));
  normalized_name text := btrim(student_nickname);
begin
  if caller is null or not exists (select 1 from auth.users where id = caller and is_anonymous is true) then
    raise exception using errcode = '42501', message = 'Student identity required.';
  end if;
  if normalized_code is null or normalized_code !~ '^[A-HJ-NP-Z2-9]{6}$'
    or normalized_name is null or char_length(normalized_name) not between 1 and 40 then
    raise exception using errcode = '22023', message = 'Enter a six-character code and nickname of 1 to 40 characters.';
  end if;
  -- Share the lifecycle lock: joining and ending cannot race past each other.
  select * into target from public.classroom_sessions where join_code = normalized_code for update;
  if not found then
    raise exception using errcode = '22023', message = 'Session unavailable. Check your code with the host.';
  end if;
  select id into existing from public.classroom_participants where session_id = target.id and auth_user_id = caller;
  -- A retry restores the original participant, even after closing; it never renames them.
  if existing is not null then return target.id; end if;
  if target.status = 'ended' then
    raise exception using errcode = '22023', message = 'Session unavailable. Check your code with the host.';
  end if;
  insert into public.classroom_participants(session_id, auth_user_id, nickname, joined_at)
    values (target.id, caller, normalized_name, clock_timestamp());
  return target.id;
end;
$$;
notify pgrst, 'reload schema';
commit;
select 'PASS: speed scoring, early round closure and leaderboards installed.' as result;
