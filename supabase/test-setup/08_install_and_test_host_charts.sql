-- TEST PROJECT ONLY. Read-only host chart extension, rollback-only fixtures.
begin;
create or replace function public.classroom_host_round(target_session uuid)
returns jsonb language sql stable security definer set search_path = ''
as $$
 select jsonb_build_object('session', to_jsonb(s), 'server_now', clock_timestamp(),
   'round_closed', not s.timed or (s.question_deadline is not null and clock_timestamp() >= coalesce(s.question_closed_at, s.question_deadline)),
   'close_reason', case when s.question_closed_at is not null then 'all_answered'
      when s.timed and clock_timestamp() >= s.question_deadline then 'time_up' else null end,
   'correct_label', case when s.timed and clock_timestamp() >= coalesce(s.question_closed_at, s.question_deadline) then c.label else null end,
   'answer_counts', (select coalesce(jsonb_agg(to_jsonb(tally) order by tally.position), '[]'::jsonb)
      from (select choice.id as choice_id, choice.label, choice.position, count(response.id)::integer as count
        from public.classroom_answer_choices choice
        left join public.classroom_responses response on response.choice_id = choice.id and response.session_id = s.id
        where choice.question_id = s.current_question_id
        group by choice.id, choice.label, choice.position) tally),
   'participant_count', (select count(*) from public.classroom_participants p where p.session_id = s.id),
   'answer_count', (select count(*) from public.classroom_responses r where r.session_id = s.id and r.question_id = s.current_question_id),
   'leaderboard', case when s.status = 'ended' or (s.timed and clock_timestamp() >= coalesce(s.question_closed_at, s.question_deadline))
      then private.classroom_rankings(s.id, clock_timestamp()) else '[]'::jsonb end)
 from public.classroom_sessions s
 left join private.classroom_answer_keys k on k.question_id = s.current_question_id
 left join public.classroom_answer_choices c on c.id = k.choice_id
 where s.id = target_session and private.classroom_owns_session(s.id);
$$;
savepoint classroom_chart_fixtures;
insert into auth.users(id, email, is_anonymous, raw_user_meta_data) values
 ('00000000-0000-4000-8000-00000000fa11', 'chart-host@example.invalid', false, '{"name":"Chart Host"}'),
 ('00000000-0000-4000-8000-00000000fa12', 'chart-outsider@example.invalid', false, '{"name":"Other Host"}'),
 ('00000000-0000-4000-8000-00000000fa13', null, true, '{}'),
 ('00000000-0000-4000-8000-00000000fa14', null, true, '{}'),
 ('00000000-0000-4000-8000-00000000fa15', null, true, '{}');
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fa11', true);
select set_config('classroom.test.chart_quiz', public.classroom_save_quiz('{"title":"Answer charts","questions":[{"prompt":"First?","choices":["Alpha","Beta","Gamma"],"correctIndex":0},{"prompt":"Second?","choices":["Left","Right"],"correctIndex":1}]}')->>'id', true);
select set_config('classroom.test.chart_session', public.classroom_create_session(current_setting('classroom.test.chart_quiz')::uuid, 'RST234', 1)::text, true);
select set_config('classroom.test.chart_q1', (select id::text from public.classroom_questions where quiz_id = current_setting('classroom.test.chart_quiz')::uuid and position = 0), true);
select set_config('classroom.test.chart_c1', (select id::text from public.classroom_answer_choices where question_id = current_setting('classroom.test.chart_q1')::uuid and position = 0), true);
select set_config('classroom.test.chart_c2', (select id::text from public.classroom_answer_choices where question_id = current_setting('classroom.test.chart_q1')::uuid and position = 1), true);
do $$ begin
 if public.classroom_host_round(current_setting('classroom.test.chart_session')::uuid)->'answer_counts' is distinct from '[]'::jsonb then raise exception 'FAIL: lobby chart'; end if;
end $$;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fa13', true);
select public.classroom_join_session('RST234', 'One');
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fa14', true);
select public.classroom_join_session('RST234', 'Two');
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fa15', true);
select public.classroom_join_session('RST234', 'Three');
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fa11', true);
select public.classroom_start_session(current_setting('classroom.test.chart_session')::uuid, 0);
do $$ declare tally jsonb; begin
 tally := public.classroom_host_round(current_setting('classroom.test.chart_session')::uuid)->'answer_counts';
 if jsonb_array_length(tally) is distinct from 3 or tally->0->>'label' is distinct from 'Alpha'
 or tally->1->>'label' is distinct from 'Beta' or tally->2->>'label' is distinct from 'Gamma'
 or (select sum((value->>'count')::integer) from jsonb_array_elements(tally)) is distinct from 0 then raise exception 'FAIL: ordered zero-vote choices'; end if;
end $$;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fa13', true);
select public.classroom_submit_vote(current_setting('classroom.test.chart_session')::uuid, current_setting('classroom.test.chart_q1')::uuid, current_setting('classroom.test.chart_c1')::uuid);
-- Exact retry must not add another counted vote.
select public.classroom_submit_vote(current_setting('classroom.test.chart_session')::uuid, current_setting('classroom.test.chart_q1')::uuid, current_setting('classroom.test.chart_c1')::uuid);
do $$ declare snap jsonb; begin
 if public.classroom_host_round(current_setting('classroom.test.chart_session')::uuid) is not null then raise exception 'FAIL: student reads host chart'; end if;
 snap := public.classroom_student_snapshot(current_setting('classroom.test.chart_session')::uuid);
 if snap ? 'answer_counts' then raise exception 'FAIL: host chart added to student snapshot'; end if;
end $$;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fa14', true);
select public.classroom_submit_vote(current_setting('classroom.test.chart_session')::uuid, current_setting('classroom.test.chart_q1')::uuid, current_setting('classroom.test.chart_c2')::uuid);
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fa11', true);
do $$ declare result jsonb; tally jsonb; begin
 result := public.classroom_host_round(current_setting('classroom.test.chart_session')::uuid); tally := result->'answer_counts';
 if (tally->0->>'count')::integer is distinct from 1 or (tally->1->>'count')::integer is distinct from 1
 or (tally->2->>'count')::integer is distinct from 0 or (result->>'answer_count')::integer is distinct from 2 then raise exception 'FAIL: partial answer counts or retry double-count'; end if;
end $$;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fa15', true);
select public.classroom_submit_vote(current_setting('classroom.test.chart_session')::uuid, current_setting('classroom.test.chart_q1')::uuid, current_setting('classroom.test.chart_c1')::uuid);
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fa11', true);
do $$ declare result jsonb; tally jsonb; begin
 result := public.classroom_host_round(current_setting('classroom.test.chart_session')::uuid); tally := result->'answer_counts';
 if (tally->0->>'count')::integer is distinct from 2 or (tally->1->>'count')::integer is distinct from 1
 or (tally->2->>'count')::integer is distinct from 0 then raise exception 'FAIL: final tally'; end if;
 if not (result->>'round_closed')::boolean or jsonb_array_length(result->'leaderboard') is distinct from 3 then raise exception 'FAIL: existing round closure/leaderboard'; end if;
end $$;
select public.classroom_advance_session(current_setting('classroom.test.chart_session')::uuid, 2);
do $$ declare tally jsonb; begin
 tally := public.classroom_host_round(current_setting('classroom.test.chart_session')::uuid)->'answer_counts';
 if jsonb_array_length(tally) is distinct from 2 or tally->0->>'label' is distinct from 'Left'
 or (select sum((value->>'count')::integer) from jsonb_array_elements(tally)) is distinct from 0 then raise exception 'FAIL: next question counts did not reset'; end if;
end $$;
reset role;
-- Move only the unanswered second round past its deadline so a second session can be created.
update private.classroom_rounds set started_at = started_at - interval '31 seconds', deadline = deadline - interval '31 seconds'
 where session_id = current_setting('classroom.test.chart_session')::uuid and question_id <> current_setting('classroom.test.chart_q1')::uuid;
update public.classroom_sessions set question_started_at = question_started_at - interval '31 seconds', question_deadline = question_deadline - interval '31 seconds'
 where id = current_setting('classroom.test.chart_session')::uuid;
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fa11', true);
select public.classroom_end_session(current_setting('classroom.test.chart_session')::uuid, 3);
-- Same quiz/choice IDs, new session: old students' responses must not enter its chart.
select set_config('classroom.test.chart_session2', public.classroom_create_session(current_setting('classroom.test.chart_quiz')::uuid, 'VWX345', 1)::text, true);
select public.classroom_start_session(current_setting('classroom.test.chart_session2')::uuid, 0);
do $$ declare tally jsonb; begin
 tally := public.classroom_host_round(current_setting('classroom.test.chart_session2')::uuid)->'answer_counts';
 if jsonb_array_length(tally) is distinct from 3 or (select sum((value->>'count')::integer) from jsonb_array_elements(tally)) is distinct from 0 then raise exception 'FAIL: old session votes counted in new session'; end if;
end $$;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fa12', true);
do $$ begin
 if public.classroom_host_round(current_setting('classroom.test.chart_session')::uuid) is not null then raise exception 'FAIL: outsider chart'; end if;
end $$;
reset role;
set local role anon;
do $$ begin
 begin
  perform public.classroom_host_round(current_setting('classroom.test.chart_session')::uuid);
  raise exception using errcode = 'XX000', message = 'FAIL: logged-out chart';
 exception when insufficient_privilege then null; end;
end $$;
reset role;
rollback to savepoint classroom_chart_fixtures;
release savepoint classroom_chart_fixtures;
notify pgrst, 'reload schema';
commit;
select 'PASS: host answer charts installed and tested; all test fixtures rolled back.' as result;
