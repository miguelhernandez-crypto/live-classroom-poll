-- classroom-test only. Clock fixtures simulate response speeds without waiting.
begin;
insert into auth.users(id, email, is_anonymous, raw_user_meta_data) values
 ('00000000-0000-4000-8000-00000000fe01', 'speed-host@example.invalid', false, '{"name":"Speed Host"}'),
 ('00000000-0000-4000-8000-00000000fe02', null, true, '{}'),
 ('00000000-0000-4000-8000-00000000fe03', null, true, '{}'),
 ('00000000-0000-4000-8000-00000000fe04', null, true, '{}'),
 ('00000000-0000-4000-8000-00000000fe05', null, true, '{}'),
 ('00000000-0000-4000-8000-00000000fe06', 'speed-outsider@example.invalid', false, '{"name":"Other Host"}');
-- Exact score curve; late/invalid input never earns points.
do $$ declare start_time timestamptz := '2026-01-01 12:00:00+00'; begin
 if private.classroom_speed_points(start_time, start_time + interval '30 seconds', start_time) <> 1000
 or private.classroom_speed_points(start_time, start_time + interval '30 seconds', start_time + interval '1 second') <> 983
 or private.classroom_speed_points(start_time, start_time + interval '30 seconds', start_time + interval '15 seconds') <> 750
 or private.classroom_speed_points(start_time, start_time + interval '30 seconds', start_time + interval '29.99 seconds') <> 500
 or private.classroom_speed_points(start_time, start_time + interval '30 seconds', start_time + interval '30 seconds') <> 0 then raise exception 'FAIL: speed score curve'; end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fe01', true);
select set_config('classroom.test.speed_quiz', public.classroom_save_quiz('{"title":"Speed game","questions":[{"prompt":"First?","choices":["Right","Wrong"],"correctIndex":0},{"prompt":"Second?","choices":["Right","Wrong"],"correctIndex":0}]}')->>'id', true);
select set_config('classroom.test.speed_session', public.classroom_create_session(current_setting('classroom.test.speed_quiz')::uuid, 'FGH789', 1)::text, true);
select set_config('classroom.test.speed_q1', (select id::text from public.classroom_questions where quiz_id = current_setting('classroom.test.speed_quiz')::uuid and position = 0), true);
select set_config('classroom.test.speed_q2', (select id::text from public.classroom_questions where quiz_id = current_setting('classroom.test.speed_quiz')::uuid and position = 1), true);
select set_config('classroom.test.speed_c1', (select id::text from public.classroom_answer_choices where question_id = current_setting('classroom.test.speed_q1')::uuid and position = 0), true);
select set_config('classroom.test.speed_wrong', (select id::text from public.classroom_answer_choices where question_id = current_setting('classroom.test.speed_q1')::uuid and position = 1), true);
select set_config('classroom.test.speed_c2', (select id::text from public.classroom_answer_choices where question_id = current_setting('classroom.test.speed_q2')::uuid and position = 0), true);
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fe02', true);
select public.classroom_join_session('FGH789', 'Fast');
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fe03', true);
select public.classroom_join_session('FGH789', 'Slow');
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fe04', true);
select public.classroom_join_session('FGH789', 'Wrong');
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fe01', true);
select public.classroom_start_session(current_setting('classroom.test.speed_session')::uuid, 0);
reset role;
-- Simulate an open round 16 seconds after start, with 14 seconds still available.
update private.classroom_rounds set started_at = started_at - interval '16 seconds', deadline = deadline - interval '16 seconds'
 where session_id = current_setting('classroom.test.speed_session')::uuid;
update public.classroom_sessions set question_started_at = question_started_at - interval '16 seconds', question_deadline = question_deadline - interval '16 seconds'
 where id = current_setting('classroom.test.speed_session')::uuid;
update public.classroom_participants set joined_at = joined_at - interval '16 seconds' where session_id = current_setting('classroom.test.speed_session')::uuid;
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fe02', true);
select set_config('classroom.test.speed_vote', public.classroom_submit_vote(current_setting('classroom.test.speed_session')::uuid, current_setting('classroom.test.speed_q1')::uuid, current_setting('classroom.test.speed_c1')::uuid)::text, true);
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fe03', true);
select public.classroom_submit_vote(current_setting('classroom.test.speed_session')::uuid, current_setting('classroom.test.speed_q1')::uuid, current_setting('classroom.test.speed_c1')::uuid);
reset role;
update public.classroom_responses r set submitted_at = rd.started_at +
 case when p.nickname = 'Fast' then interval '1 second' else interval '15 seconds' end
 from public.classroom_participants p, private.classroom_rounds rd
 where r.participant_id = p.id and r.session_id = rd.session_id and r.question_id = rd.question_id
 and r.session_id = current_setting('classroom.test.speed_session')::uuid;
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fe02', true);
do $$ declare snap jsonb; begin
 snap := public.classroom_student_snapshot(current_setting('classroom.test.speed_session')::uuid);
 if (snap->>'round_closed')::boolean or snap->'leaderboard' <> '[]'::jsonb or snap->'correct_choice_id' <> 'null'::jsonb
 or (snap->>'total_points')::integer <> 0 then raise exception 'FAIL: premature closure or score/key leak'; end if;
end $$;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fe01', true);
do $$ begin
 if (public.classroom_host_round(current_setting('classroom.test.speed_session')::uuid)->>'answer_count')::integer <> 2 then raise exception 'FAIL: host answer count'; end if;
 begin
  perform public.classroom_advance_session(current_setting('classroom.test.speed_session')::uuid, 1);
  raise exception using errcode = 'XX000', message = 'FAIL: next before all answers';
 exception when object_not_in_prerequisite_state then null; end;
end $$;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fe04', true);
-- Last student answers incorrectly; still closes the round immediately.
select public.classroom_submit_vote(current_setting('classroom.test.speed_session')::uuid, current_setting('classroom.test.speed_q1')::uuid, current_setting('classroom.test.speed_wrong')::uuid);
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fe02', true);
do $$ declare snap jsonb; board jsonb; begin
 snap := public.classroom_student_snapshot(current_setting('classroom.test.speed_session')::uuid);
 board := snap->'leaderboard';
 if not (snap->>'round_closed')::boolean or snap->>'close_reason' <> 'all_answered'
 or (snap->>'awarded_points')::integer <> 983 or (snap->>'total_points')::integer <> 983 then raise exception 'FAIL: early reveal/fast score'; end if;
 if jsonb_array_length(board) <> 3 or board->0->>'nickname' <> 'Fast' or (board->0->>'points')::integer <> 983
 or board->1->>'nickname' <> 'Slow' or (board->1->>'points')::integer <> 750
 or board->2->>'nickname' <> 'Wrong' or (board->2->>'points')::integer <> 0 then raise exception 'FAIL: leaderboard ordering'; end if;
 if (board->0) ? 'auth_user_id' or (board->0) ? 'choice_id' then raise exception 'FAIL: leaderboard private fields'; end if;
 if public.classroom_submit_vote(current_setting('classroom.test.speed_session')::uuid, current_setting('classroom.test.speed_q1')::uuid, current_setting('classroom.test.speed_c1')::uuid)::text <> current_setting('classroom.test.speed_vote') then raise exception 'FAIL: idempotent retry'; end if;
 if (public.classroom_student_snapshot(current_setting('classroom.test.speed_session')::uuid)->>'total_points')::integer <> 983 then raise exception 'FAIL: duplicate points'; end if;
 if (select count(*) from public.classroom_participants where session_id = current_setting('classroom.test.speed_session')::uuid) <> 1 then raise exception 'FAIL: raw student roster exposed'; end if;
end $$;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fe05', true);
-- Late joining cannot reopen an early-closed round.
select public.classroom_join_session('FGH789', 'Late');
do $$ begin
 begin
  perform public.classroom_submit_vote(current_setting('classroom.test.speed_session')::uuid, current_setting('classroom.test.speed_q1')::uuid, current_setting('classroom.test.speed_c1')::uuid);
  raise exception using errcode = 'XX000', message = 'FAIL: late arrival reopened round';
 exception when object_not_in_prerequisite_state then null; end;
 if not (public.classroom_student_snapshot(current_setting('classroom.test.speed_session')::uuid)->>'round_closed')::boolean then raise exception 'FAIL: early close not durable'; end if;
end $$;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fe06', true);
do $$ begin
 if public.classroom_host_round(current_setting('classroom.test.speed_session')::uuid) is not null
 or public.classroom_student_snapshot(current_setting('classroom.test.speed_session')::uuid) is not null then raise exception 'FAIL: outsider leaderboard'; end if;
 begin
  perform private.classroom_rankings(current_setting('classroom.test.speed_session')::uuid, clock_timestamp());
  raise exception using errcode = 'XX000', message = 'FAIL: raw ranking helper';
 exception when insufficient_privilege then null; end;
end $$;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fe01', true);
do $$ begin
 if not exists (select 1 from public.classroom_sessions where id = current_setting('classroom.test.speed_session')::uuid
 and revision = 2 and question_closed_at is not null and question_closed_at < question_deadline and scoring_mode = 'speed') then raise exception 'FAIL: durable early close/revision'; end if;
end $$;
select public.classroom_advance_session(current_setting('classroom.test.speed_session')::uuid, 2);
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fe02', true);
do $$ declare snap jsonb; begin
 snap := public.classroom_student_snapshot(current_setting('classroom.test.speed_session')::uuid);
 if (snap->>'round_closed')::boolean or snap->'leaderboard' <> '[]'::jsonb or (snap->>'total_points')::integer <> 983 then raise exception 'FAIL: next round reset'; end if;
end $$;
select public.classroom_submit_vote(current_setting('classroom.test.speed_session')::uuid, current_setting('classroom.test.speed_q2')::uuid, current_setting('classroom.test.speed_c2')::uuid);
reset role;
update public.classroom_responses r set submitted_at = rd.started_at + interval '1 second'
 from private.classroom_rounds rd where r.session_id = rd.session_id and r.question_id = rd.question_id
 and r.session_id = current_setting('classroom.test.speed_session')::uuid and r.question_id = current_setting('classroom.test.speed_q2')::uuid;
-- Natural deadline still closes when some students do not answer.
update private.classroom_rounds set started_at = started_at - interval '31 seconds', deadline = deadline - interval '31 seconds'
 where session_id = current_setting('classroom.test.speed_session')::uuid and question_id = current_setting('classroom.test.speed_q2')::uuid;
update public.classroom_sessions set question_started_at = question_started_at - interval '31 seconds', question_deadline = question_deadline - interval '31 seconds'
 where id = current_setting('classroom.test.speed_session')::uuid;
update public.classroom_responses set submitted_at = submitted_at - interval '31 seconds'
 where session_id = current_setting('classroom.test.speed_session')::uuid and question_id = current_setting('classroom.test.speed_q2')::uuid;
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fe02', true);
do $$ declare snap jsonb; begin
 snap := public.classroom_student_snapshot(current_setting('classroom.test.speed_session')::uuid);
 if snap->>'close_reason' <> 'time_up' or (snap->>'total_points')::integer <> 1966 then raise exception 'FAIL: time-up totals'; end if;
end $$;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fe01', true);
select public.classroom_end_session(current_setting('classroom.test.speed_session')::uuid, 3);
do $$ declare result jsonb; begin
 result := public.classroom_host_round(current_setting('classroom.test.speed_session')::uuid);
 if result->'session'->>'status' <> 'ended' or jsonb_array_length(result->'leaderboard') <> 4
 or result->'leaderboard'->0->>'nickname' <> 'Fast' or (result->'leaderboard'->0->>'points')::integer <> 1966 then raise exception 'FAIL: final podium data'; end if;
end $$;
-- Starting with an empty lobby must not instantly reveal the answer.
select set_config('classroom.test.empty_speed', public.classroom_create_session(current_setting('classroom.test.speed_quiz')::uuid, 'JKL234', 1)::text, true);
select public.classroom_start_session(current_setting('classroom.test.empty_speed')::uuid, 0);
do $$ begin
 if (public.classroom_host_round(current_setting('classroom.test.empty_speed')::uuid)->>'round_closed')::boolean then raise exception 'FAIL: empty lobby automatically closed'; end if;
end $$;
reset role;
set local role anon;
do $$ begin
 begin
  perform public.classroom_host_round(current_setting('classroom.test.speed_session')::uuid);
  raise exception using errcode = 'XX000', message = 'FAIL: logged out board';
 exception when insufficient_privilege then null; end;
end $$;
reset role;
rollback;
select 'PASS: speed scores, all-answered closure, private rankings and final results; fixtures rolled back.' as result;
