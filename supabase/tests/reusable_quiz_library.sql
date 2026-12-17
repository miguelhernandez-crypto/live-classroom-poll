-- classroom-test only: reuse one library quiz and preserve historical content/results.
begin;
insert into auth.users(id, email, is_anonymous, raw_user_meta_data) values
 ('00000000-0000-4000-8000-00000000ff01', 'reuse-host@example.invalid', false, '{"name":"Reuse Host"}'),
 ('00000000-0000-4000-8000-00000000ff02', 'reuse-outsider@example.invalid', false, '{"name":"Other Host"}'),
 ('00000000-0000-4000-8000-00000000ff03', null, true, '{}');
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000ff01', true);
select set_config('classroom.test.reuse_root', public.classroom_save_quiz('{"title":"Same quiz","questions":[{"prompt":"Original question","choices":["Original right","Original wrong"],"correctIndex":0}]}')->>'id', true);
select set_config('classroom.test.reuse_session', public.classroom_create_session(current_setting('classroom.test.reuse_root')::uuid, 'MNP456', 1)::text, true);
select set_config('classroom.test.reuse_q1', (select id::text from public.classroom_questions where quiz_id = current_setting('classroom.test.reuse_root')::uuid), true);
select set_config('classroom.test.reuse_c1', (select id::text from public.classroom_answer_choices where question_id = current_setting('classroom.test.reuse_q1')::uuid and position = 0), true);
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000ff03', true);
select public.classroom_join_session('MNP456', 'Student');
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000ff01', true);
select public.classroom_start_session(current_setting('classroom.test.reuse_session')::uuid, 0);
-- Edit while the old session is live; old content must stay frozen for that session.
select set_config('classroom.test.reuse_head2', public.classroom_save_quiz('{"title":"Same quiz updated","questions":[{"prompt":"Updated question","choices":["New wrong","New right"],"correctIndex":1}]}', current_setting('classroom.test.reuse_root')::uuid, 1)->>'id', true);
do $$ declare latest public.classroom_quizzes%rowtype; begin
 select * into latest from public.classroom_quizzes where id = current_setting('classroom.test.reuse_head2')::uuid;
 if latest.id = current_setting('classroom.test.reuse_root')::uuid or latest.library_id <> current_setting('classroom.test.reuse_root')::uuid
   or latest.version <> 2 or latest.archived or latest.locked_at is not null then raise exception 'FAIL: current library revision'; end if;
 if (select count(*) from public.classroom_quizzes where library_id = latest.library_id and not archived) <> 1 then raise exception 'FAIL: multiple library entries'; end if;
 if not exists (select 1 from public.classroom_quizzes where id = latest.library_id and archived)
 or not exists (select 1 from public.classroom_questions where id = current_setting('classroom.test.reuse_q1')::uuid and prompt = 'Original question')
 or not exists (select 1 from public.classroom_answer_choices where id = current_setting('classroom.test.reuse_c1')::uuid and label = 'Original right') then raise exception 'FAIL: old content changed'; end if;
 -- One active session across the entire library, including older revisions.
 if public.classroom_create_session(latest.id, 'PQR567', 2)::text <> current_setting('classroom.test.reuse_session') then raise exception 'FAIL: duplicate active library session'; end if;
 begin
  perform public.classroom_save_quiz('{"title":"Stale tab","questions":[]}', latest.library_id, 1);
  raise exception using errcode = 'XX000', message = 'FAIL: stale archived revision overwrote new quiz';
 exception when serialization_failure then null; end;
 begin
  perform public.classroom_create_session(latest.library_id, 'STU678', 1);
  raise exception using errcode = 'XX000', message = 'FAIL: hosted stale revision';
 exception when serialization_failure then null; end;
end $$;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000ff03', true);
do $$ declare snap jsonb; begin
 snap := public.classroom_student_snapshot(current_setting('classroom.test.reuse_session')::uuid);
 if snap->'question'->>'prompt' <> 'Original question' or snap->'choices'->0->>'label' <> 'Original right' then raise exception 'FAIL: live session saw edited content'; end if;
end $$;
select public.classroom_submit_vote(current_setting('classroom.test.reuse_session')::uuid, current_setting('classroom.test.reuse_q1')::uuid, current_setting('classroom.test.reuse_c1')::uuid);
select set_config('classroom.test.reuse_score', public.classroom_student_snapshot(current_setting('classroom.test.reuse_session')::uuid)->>'total_points', true);
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000ff01', true);
select public.classroom_end_session(current_setting('classroom.test.reuse_session')::uuid, 2);
-- Saving an unhosted revision updates it in place instead of making more records.
do $$ declare result jsonb; begin
 result := public.classroom_save_quiz('{"title":"Same quiz final","questions":[{"prompt":"Final question","choices":["New wrong","New right"],"correctIndex":1}]}', current_setting('classroom.test.reuse_head2')::uuid, 2);
 if result->>'id' <> current_setting('classroom.test.reuse_head2') or (result->>'version')::integer <> 3
 or result->>'library_id' <> current_setting('classroom.test.reuse_root') then raise exception 'FAIL: editable draft changed library identity'; end if;
 if (select count(*) from public.classroom_quizzes where library_id = current_setting('classroom.test.reuse_root')::uuid) <> 2 then raise exception 'FAIL: ordinary save created extra revisions'; end if;
end $$;
select set_config('classroom.test.reuse_session2', public.classroom_create_session(current_setting('classroom.test.reuse_head2')::uuid, 'PQR567', 3)::text, true);
do $$ begin
 if not exists (select 1 from public.classroom_sessions where id = current_setting('classroom.test.reuse_session2')::uuid and quiz_id = current_setting('classroom.test.reuse_head2')::uuid)
 or not exists (select 1 from public.classroom_questions where quiz_id = current_setting('classroom.test.reuse_head2')::uuid and prompt = 'Final question') then raise exception 'FAIL: next class uses edited quiz'; end if;
 if (select count(*) from jsonb_each(public.classroom_quiz_answer_key(current_setting('classroom.test.reuse_head2')::uuid))) <> 1 then raise exception 'FAIL: edited answer key'; end if;
end $$;
-- Editing the hosted revision again still yields one visible library entry.
select set_config('classroom.test.reuse_head3', public.classroom_save_quiz('{"title":"Same quiz for next class","questions":[{"prompt":"Third revision","choices":["A","B"],"correctIndex":0}]}', current_setting('classroom.test.reuse_head2')::uuid, 3)->>'id', true);
do $$ begin
 if (select count(*) from public.classroom_quizzes where library_id = current_setting('classroom.test.reuse_root')::uuid and not archived) <> 1 then raise exception 'FAIL: duplicate visible quiz'; end if;
 if not exists (select 1 from public.classroom_quizzes where id = current_setting('classroom.test.reuse_head3')::uuid and library_id = current_setting('classroom.test.reuse_root')::uuid and version = 4) then raise exception 'FAIL: library version sequence'; end if;
end $$;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000ff02', true);
do $$ begin
 begin
  perform public.classroom_save_quiz('{"title":"Outsider edit","questions":[]}', current_setting('classroom.test.reuse_head3')::uuid, 4);
  raise exception using errcode = 'XX000', message = 'FAIL: outsider edited library';
 exception when insufficient_privilege then null; end;
 if exists (select 1 from public.classroom_quizzes where library_id = current_setting('classroom.test.reuse_root')::uuid) then raise exception 'FAIL: outsider library read'; end if;
end $$;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000ff03', true);
do $$ declare snap jsonb; begin
 snap := public.classroom_student_snapshot(current_setting('classroom.test.reuse_session')::uuid);
 if snap->>'total_points' <> current_setting('classroom.test.reuse_score') or snap->>'correct_choice_id' <> current_setting('classroom.test.reuse_c1') then raise exception 'FAIL: historical points/key changed'; end if;
 if snap->'question'->>'prompt' <> 'Original question' then raise exception 'FAIL: historical question changed'; end if;
 begin
  perform public.classroom_save_quiz('{"title":"Student edit","questions":[]}', current_setting('classroom.test.reuse_head3')::uuid, 4);
  raise exception using errcode = 'XX000', message = 'FAIL: student edited library';
 exception when insufficient_privilege then null; end;
 if exists (select 1 from public.classroom_quizzes where library_id = current_setting('classroom.test.reuse_root')::uuid) then raise exception 'FAIL: student quiz library exposed'; end if;
end $$;
reset role;
rollback;
select 'PASS: one editable quiz, future-session edits, immutable history and version/owner safety; fixtures rolled back.' as result;
