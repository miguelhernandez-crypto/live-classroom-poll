-- classroom-test ONLY; requires 202612170003_quiz_management.sql.
-- Complete rollback-only synthetic fixture test. No real user data copied.
begin;
insert into auth.users(id, email, is_anonymous, raw_user_meta_data) values
  ('00000000-0000-4000-8000-00000000ea01', 'quiz-owner@example.invalid', false, '{"name":"Quiz Owner"}'),
  ('00000000-0000-4000-8000-00000000ea02', 'quiz-outsider@example.invalid', false, '{"name":"Other Host"}'),
  ('00000000-0000-4000-8000-00000000ea03', null, true, '{"role":"host"}');

set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000ea01', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-00000000ea01","role":"authenticated","is_anonymous":false}', true);
select set_config('classroom.test.quiz', public.classroom_save_quiz(
  '{"title":" Web basics ","questions":[{"prompt":" First question ","choices":[" First answer ","Second answer"]},{"prompt":"Second question","choices":[]}]}'
) ->> 'id', true);

do $$
declare target uuid := current_setting('classroom.test.quiz')::uuid;
begin
  if not exists (select 1 from public.classroom_quizzes
    where id = target and owner_id = auth.uid() and title = 'Web basics' and version = 1) then
    raise exception 'FAIL: quiz creation/normalization/ownership';
  end if;
  if (select count(*) from public.classroom_questions where quiz_id = target) <> 2
    or not exists (select 1 from public.classroom_questions where quiz_id = target and position = 0 and prompt = 'First question')
    or (select count(*) from public.classroom_answer_choices c join public.classroom_questions q on q.id = c.question_id where q.quiz_id = target) <> 2 then
    raise exception 'FAIL: question/choice persistence and ordering';
  end if;
  perform public.classroom_save_quiz('{"title":"Empty draft","questions":[]}');
  perform public.classroom_save_quiz('{"title":"Edited quiz","questions":[{"prompt":"Replacement question","choices":["A","B","C"]}]}', target, 1);
  if not exists (select 1 from public.classroom_quizzes where id = target and version = 2 and title = 'Edited quiz')
    or (select count(*) from public.classroom_questions where quiz_id = target) <> 1
    or (select count(*) from public.classroom_answer_choices c join public.classroom_questions q on q.id = c.question_id where q.quiz_id = target) <> 3 then
    raise exception 'FAIL: atomic content replacement/version increment';
  end if;
  begin
    perform public.classroom_save_quiz('{"title":"Stale overwrite","questions":[]}', target, 1);
    raise exception using errcode = 'XX000', message = 'FAIL: stale version overwrote newer data';
  exception when serialization_failure then null; end;
  begin
    perform public.classroom_save_quiz('{"title":"No version","questions":[]}', target, null);
    raise exception using errcode = 'XX000', message = 'FAIL: missing expected version accepted';
  exception when serialization_failure then null; end;
  begin
    perform public.classroom_save_quiz('{"title":" ","questions":[]}', target, 2);
    raise exception using errcode = 'XX000', message = 'FAIL: blank title accepted';
  exception when invalid_parameter_value then null; end;
  begin
    perform public.classroom_save_quiz('{"title":"Too many choices","questions":[{"prompt":"Q","choices":["1","2","3","4","5","6","7"]}]}', target, 2);
    raise exception using errcode = 'XX000', message = 'FAIL: seven choices accepted';
  exception when invalid_parameter_value then null; end;
  begin
    perform public.classroom_save_quiz(jsonb_build_object('title', 'Too many questions',
      'questions', (select jsonb_agg(jsonb_build_object('prompt', 'Q', 'choices', '[]'::jsonb)) from generate_series(1, 51))), target, 2);
    raise exception using errcode = 'XX000', message = 'FAIL: fifty-one questions accepted';
  exception when invalid_parameter_value then null; end;
  begin
    perform public.classroom_save_quiz('{"title":"Bad choice","questions":[{"prompt":"Q","choices":[null]}]}', target, 2);
    raise exception using errcode = 'XX000', message = 'FAIL: nonstring choice accepted';
  exception when invalid_parameter_value then null; end;
  if not exists (select 1 from public.classroom_quizzes where id = target and version = 2 and title = 'Edited quiz')
    or (select count(*) from public.classroom_questions where quiz_id = target) <> 1 then
    raise exception 'FAIL: rejected saves altered existing draft';
  end if;
end;
$$;

select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000ea02', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-00000000ea02","role":"authenticated","is_anonymous":false}', true);
do $$ begin
  if exists (select 1 from public.classroom_quizzes where id = current_setting('classroom.test.quiz')::uuid) then
    raise exception 'FAIL: other host reads owned quiz';
  end if;
  begin
    perform public.classroom_save_quiz('{"title":"Stolen quiz","questions":[]}', current_setting('classroom.test.quiz')::uuid, 2);
    raise exception using errcode = 'XX000', message = 'FAIL: other host edits owned quiz';
  exception when insufficient_privilege then null; end;
end $$;

select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000ea03', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-00000000ea03","role":"authenticated","is_anonymous":true}', true);
do $$ begin
  begin
    perform public.classroom_save_quiz('{"title":"Guest quiz","questions":[]}');
    raise exception using errcode = 'XX000', message = 'FAIL: anonymous identity creates quiz';
  exception when insufficient_privilege then null; end;
end $$;
reset role;

update public.classroom_quizzes set locked_at = now()
where id = current_setting('classroom.test.quiz')::uuid;
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000ea01', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-00000000ea01","role":"authenticated","is_anonymous":false}', true);
do $$ begin
  begin
    perform public.classroom_save_quiz('{"title":"Rewrite hosted quiz","questions":[]}', current_setting('classroom.test.quiz')::uuid, 2);
    raise exception using errcode = 'XX000', message = 'FAIL: hosted quiz content changed';
  exception when object_not_in_prerequisite_state then null; end;
end $$;
reset role;
set local role anon;
do $$ begin
  begin
    perform public.classroom_save_quiz('{"title":"Logged out quiz","questions":[]}');
    raise exception using errcode = 'XX000', message = 'FAIL: logged-out quiz creation';
  exception when insufficient_privilege then null; end;
end $$;
reset role;
rollback;
select 'PASS: quiz drafts, atomic saves, stale-version protection and host permissions; all fixtures rolled back.' as result;
