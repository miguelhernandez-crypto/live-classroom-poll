-- classroom-test only; requires 202612170004_session_lifecycle.sql.
begin;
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
rollback;
select 'PASS: host lifecycle, code uniqueness, frozen content, copying and stale-control protection; all fixtures rolled back.' as result;
