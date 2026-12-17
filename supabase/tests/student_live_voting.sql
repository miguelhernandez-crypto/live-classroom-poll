-- classroom-test only. All synthetic data rolled back.
begin;
insert into auth.users(id, email, is_anonymous, raw_user_meta_data) values
 ('00000000-0000-4000-8000-00000000fc01', 'vote-host@example.invalid', false, '{"name":"Vote Host"}'),
 ('00000000-0000-4000-8000-00000000fc02', null, true, '{}'),
 ('00000000-0000-4000-8000-00000000fc03', null, true, '{"role":"host"}');
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fc01', true);
select set_config('classroom.test.vote_quiz', public.classroom_save_quiz('{"title":"Voting","questions":[{"prompt":"First?","choices":["Yes","No"]},{"prompt":"Second?","choices":["Left","Right"]}]}')->>'id', true);
select set_config('classroom.test.vote_session', public.classroom_create_session(current_setting('classroom.test.vote_quiz')::uuid, 'VWX678', 1)::text, true);
select set_config('classroom.test.vote_q1', (select id::text from public.classroom_questions where quiz_id = current_setting('classroom.test.vote_quiz')::uuid and position = 0), true);
select set_config('classroom.test.vote_q2', (select id::text from public.classroom_questions where quiz_id = current_setting('classroom.test.vote_quiz')::uuid and position = 1), true);
select set_config('classroom.test.vote_c1', (select id::text from public.classroom_answer_choices where question_id = current_setting('classroom.test.vote_q1')::uuid and position = 0), true);
select set_config('classroom.test.vote_c1b', (select id::text from public.classroom_answer_choices where question_id = current_setting('classroom.test.vote_q1')::uuid and position = 1), true);
select set_config('classroom.test.vote_c2', (select id::text from public.classroom_answer_choices where question_id = current_setting('classroom.test.vote_q2')::uuid and position = 0), true);
-- Anonymous unjoined caller sees no snapshot, cannot vote.
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fc02', true);
do $$ begin
 if public.classroom_student_snapshot(current_setting('classroom.test.vote_session')::uuid) is not null then raise exception 'FAIL: unjoined snapshot'; end if;
 begin
  perform public.classroom_submit_vote(current_setting('classroom.test.vote_session')::uuid, current_setting('classroom.test.vote_q1')::uuid, current_setting('classroom.test.vote_c1')::uuid);
  raise exception using errcode = 'XX000', message = 'FAIL: unjoined vote';
 exception when insufficient_privilege then null; end;
end $$;
select public.classroom_join_session('VWX678', 'Alex');
do $$ declare snap jsonb; begin
 snap := public.classroom_student_snapshot(current_setting('classroom.test.vote_session')::uuid);
 if snap->'session'->>'status' <> 'lobby' or snap->'question' <> 'null'::jsonb or snap->'choices' <> '[]'::jsonb then raise exception 'FAIL: lobby snapshot'; end if;
 begin
  perform public.classroom_submit_vote(current_setting('classroom.test.vote_session')::uuid, current_setting('classroom.test.vote_q1')::uuid, current_setting('classroom.test.vote_c1')::uuid);
  raise exception using errcode = 'XX000', message = 'FAIL: lobby vote';
 exception when object_not_in_prerequisite_state then null; end;
end $$;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fc01', true);
select public.classroom_start_session(current_setting('classroom.test.vote_session')::uuid, 0);
do $$ begin
 if public.classroom_student_snapshot(current_setting('classroom.test.vote_session')::uuid) is not null then raise exception 'FAIL: host student snapshot'; end if;
 begin
  perform public.classroom_submit_vote(current_setting('classroom.test.vote_session')::uuid, current_setting('classroom.test.vote_q1')::uuid, current_setting('classroom.test.vote_c1')::uuid);
  raise exception using errcode = 'XX000', message = 'FAIL: host vote';
 exception when insufficient_privilege then null; end;
end $$;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fc02', true);
do $$ declare snap jsonb; begin
 snap := public.classroom_student_snapshot(current_setting('classroom.test.vote_session')::uuid);
 if snap->'question'->>'id' <> current_setting('classroom.test.vote_q1') or jsonb_array_length(snap->'choices') <> 2 then raise exception 'FAIL: live snapshot'; end if;
 begin
  perform public.classroom_submit_vote(current_setting('classroom.test.vote_session')::uuid, current_setting('classroom.test.vote_q2')::uuid, current_setting('classroom.test.vote_c2')::uuid);
  raise exception using errcode = 'XX000', message = 'FAIL: future question vote';
 exception when object_not_in_prerequisite_state then null; end;
 begin
  perform public.classroom_submit_vote(current_setting('classroom.test.vote_session')::uuid, current_setting('classroom.test.vote_q1')::uuid, current_setting('classroom.test.vote_c2')::uuid);
  raise exception using errcode = 'XX000', message = 'FAIL: wrong question choice';
 exception when invalid_parameter_value then null; end;
end $$;
select set_config('classroom.test.vote_id', public.classroom_submit_vote(current_setting('classroom.test.vote_session')::uuid, current_setting('classroom.test.vote_q1')::uuid, current_setting('classroom.test.vote_c1')::uuid)::text, true);
do $$ declare snap jsonb; begin
 if public.classroom_submit_vote(current_setting('classroom.test.vote_session')::uuid, current_setting('classroom.test.vote_q1')::uuid, current_setting('classroom.test.vote_c1')::uuid)::text <> current_setting('classroom.test.vote_id') then raise exception 'FAIL: retry confirmation'; end if;
 if (select count(*) from public.classroom_responses where session_id = current_setting('classroom.test.vote_session')::uuid) <> 1 then raise exception 'FAIL: duplicate vote'; end if;
 snap := public.classroom_student_snapshot(current_setting('classroom.test.vote_session')::uuid);
 if snap->'response'->>'id' <> current_setting('classroom.test.vote_id') then raise exception 'FAIL: saved answer snapshot'; end if;
 begin
  perform public.classroom_submit_vote(current_setting('classroom.test.vote_session')::uuid, current_setting('classroom.test.vote_q1')::uuid, current_setting('classroom.test.vote_c1b')::uuid);
  raise exception using errcode = 'XX000', message = 'FAIL: changed answer';
 exception when object_not_in_prerequisite_state then null; end;
 begin
  update public.classroom_responses set choice_id = current_setting('classroom.test.vote_c1b')::uuid where id = current_setting('classroom.test.vote_id')::uuid;
  raise exception using errcode = 'XX000', message = 'FAIL: raw response update';
 exception when insufficient_privilege then null; end;
end $$;
-- Other joined student has no access to Alex's response, including through snapshot.
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fc03', true);
select public.classroom_join_session('VWX678', 'Blair');
do $$ declare snap jsonb; begin
 snap := public.classroom_student_snapshot(current_setting('classroom.test.vote_session')::uuid);
 if snap->'response' <> 'null'::jsonb or exists (select 1 from public.classroom_responses) then raise exception 'FAIL: another student response leaked'; end if;
end $$;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fc01', true);
select public.classroom_advance_session(current_setting('classroom.test.vote_session')::uuid, 1);
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fc03', true);
do $$ begin
 begin
  perform public.classroom_submit_vote(current_setting('classroom.test.vote_session')::uuid, current_setting('classroom.test.vote_q1')::uuid, current_setting('classroom.test.vote_c1')::uuid);
  raise exception using errcode = 'XX000', message = 'FAIL: late vote after advance';
 exception when object_not_in_prerequisite_state then null; end;
 if public.classroom_student_snapshot(current_setting('classroom.test.vote_session')::uuid)->'question'->>'id' <> current_setting('classroom.test.vote_q2') then raise exception 'FAIL: next question snapshot'; end if;
end $$;
select public.classroom_submit_vote(current_setting('classroom.test.vote_session')::uuid, current_setting('classroom.test.vote_q2')::uuid, current_setting('classroom.test.vote_c2')::uuid);
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fc01', true);
select public.classroom_end_session(current_setting('classroom.test.vote_session')::uuid, 2);
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fc02', true);
do $$ declare snap jsonb; begin
 snap := public.classroom_student_snapshot(current_setting('classroom.test.vote_session')::uuid);
 if snap->'session'->>'status' <> 'ended' or snap->'question' <> 'null'::jsonb or snap->'choices' <> '[]'::jsonb then raise exception 'FAIL: ended snapshot'; end if;
 begin
  perform public.classroom_submit_vote(current_setting('classroom.test.vote_session')::uuid, current_setting('classroom.test.vote_q2')::uuid, current_setting('classroom.test.vote_c2')::uuid);
  raise exception using errcode = 'XX000', message = 'FAIL: vote after end';
 exception when object_not_in_prerequisite_state then null; end;
 if public.classroom_submit_vote(current_setting('classroom.test.vote_session')::uuid, current_setting('classroom.test.vote_q1')::uuid, current_setting('classroom.test.vote_c1')::uuid)::text <> current_setting('classroom.test.vote_id') then raise exception 'FAIL: saved retry after close'; end if;
end $$;
reset role;
set local role anon;
do $$ begin
 begin
  perform public.classroom_student_snapshot(current_setting('classroom.test.vote_session')::uuid);
  raise exception using errcode = 'XX000', message = 'FAIL: logged out snapshot';
 exception when insufficient_privilege then null; end;
 begin
  perform public.classroom_submit_vote(current_setting('classroom.test.vote_session')::uuid, current_setting('classroom.test.vote_q1')::uuid, current_setting('classroom.test.vote_c1')::uuid);
  raise exception using errcode = 'XX000', message = 'FAIL: logged out vote';
 exception when insufficient_privilege then null; end;
end $$;
reset role;
rollback;
select 'PASS: voting, retries, closed questions and private snapshots; fixtures rolled back.' as result;
