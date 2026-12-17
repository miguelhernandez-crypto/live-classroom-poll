-- TEST PROJECT ONLY. Atomic live student install and rollback-only fixtures.
begin;
create function public.classroom_student_snapshot(target_session uuid)
returns jsonb language sql stable security definer set search_path = ''
as $$
 select jsonb_build_object(
   'session', to_jsonb(s), 'participant', to_jsonb(p),
   'question', case when s.status = 'live' then to_jsonb(q) else null end,
   'choices', case when s.status = 'live' then coalesce((select jsonb_agg(to_jsonb(c) order by c.position)
       from public.classroom_answer_choices c where c.question_id = q.id), '[]'::jsonb) else '[]'::jsonb end,
   'response', case when s.status = 'live' then (select to_jsonb(r) from public.classroom_responses r
       where r.participant_id = p.id and r.question_id = s.current_question_id) else null end
 )
 from public.classroom_sessions s
 join public.classroom_participants p on p.session_id = s.id and p.auth_user_id = auth.uid()
 join auth.users u on u.id = p.auth_user_id and u.is_anonymous is true
 left join public.classroom_questions q on q.id = s.current_question_id and q.quiz_id = s.quiz_id
 where s.id = target_session;
$$;

create function public.classroom_submit_vote(target_session uuid, target_question uuid, selected_choice uuid)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
 caller uuid := auth.uid();
 s public.classroom_sessions%rowtype;
 participant uuid;
 existing public.classroom_responses%rowtype;
 response_id uuid;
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
 if not exists (select 1 from public.classroom_answer_choices where id = selected_choice and question_id = target_question) then
   raise exception using errcode = '22023', message = 'Choose an answer to the current question.';
 end if;
 insert into public.classroom_responses(session_id, quiz_id, participant_id, question_id, choice_id)
 values (s.id, s.quiz_id, participant, target_question, selected_choice) returning id into response_id;
 return response_id;
end;
$$;
revoke all on function public.classroom_student_snapshot(uuid) from public, anon, authenticated;
revoke all on function public.classroom_submit_vote(uuid, uuid, uuid) from public, anon, authenticated;
grant execute on function public.classroom_student_snapshot(uuid) to authenticated;
grant execute on function public.classroom_submit_vote(uuid, uuid, uuid) to authenticated;
-- Add only required classroom tables. Preserve existing publication membership.
do $$ declare target text; begin
 if not exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
   create publication supabase_realtime;
 end if;
 foreach target in array array['classroom_sessions','classroom_participants','classroom_responses'] loop
   if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = target) then
     execute format('alter publication supabase_realtime add table public.%I', target);
   end if;
 end loop;
end $$;
savepoint classroom_vote_fixtures;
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
rollback to savepoint classroom_vote_fixtures;
release savepoint classroom_vote_fixtures;
notify pgrst, 'reload schema';
commit;
select 'PASS: live questions, voting and realtime installed and tested; all test fixtures rolled back.' as result;
