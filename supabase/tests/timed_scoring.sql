-- classroom-test only. Test clock is moved using privileged fixture updates; no waiting required.
begin;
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
rollback;
select 'PASS: timed rounds, private answers, deadline enforcement, reveal and scores; fixtures rolled back.' as result;
