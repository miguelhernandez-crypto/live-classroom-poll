-- classroom-test ONLY, after 202612170002_classroom_schema_and_security.sql.
-- SQL identity/role simulations with synthetic fixtures; run complete file.
begin;

insert into auth.users(id, email, is_anonymous, raw_user_meta_data) values
  ('00000000-0000-4000-8000-00000000da01', 'classroom-host-a@example.invalid', false, '{"name":"Host A"}'),
  ('00000000-0000-4000-8000-00000000da02', 'classroom-host-b@example.invalid', false, '{"name":"Host B"}'),
  ('00000000-0000-4000-8000-00000000da03', null, true, '{"name":"Student One"}'),
  ('00000000-0000-4000-8000-00000000da04', null, true, '{"name":"Student Two"}'),
  ('00000000-0000-4000-8000-00000000da05', null, true, '{"role":"host"}');

insert into public.classroom_quizzes(id, owner_id, title, locked_at) values
  ('00000000-0000-4000-8000-00000000db01', '00000000-0000-4000-8000-00000000da01', 'Quiz A', now()),
  ('00000000-0000-4000-8000-00000000db02', '00000000-0000-4000-8000-00000000da02', 'Quiz B', now());
insert into public.classroom_questions(id, quiz_id, prompt, position) values
  ('00000000-0000-4000-8000-00000000dc01', '00000000-0000-4000-8000-00000000db01', 'Active A question', 0),
  ('00000000-0000-4000-8000-00000000dc02', '00000000-0000-4000-8000-00000000db01', 'Future A question', 1),
  ('00000000-0000-4000-8000-00000000dc03', '00000000-0000-4000-8000-00000000db02', 'B question', 0);
insert into public.classroom_answer_choices(id, question_id, label, position) values
  ('00000000-0000-4000-8000-00000000dd01', '00000000-0000-4000-8000-00000000dc01', 'Active A choice one', 0),
  ('00000000-0000-4000-8000-00000000dd02', '00000000-0000-4000-8000-00000000dc01', 'Active A choice two', 1),
  ('00000000-0000-4000-8000-00000000dd03', '00000000-0000-4000-8000-00000000dc02', 'Future A choice one', 0),
  ('00000000-0000-4000-8000-00000000dd04', '00000000-0000-4000-8000-00000000dc02', 'Future A choice two', 1),
  ('00000000-0000-4000-8000-00000000dd05', '00000000-0000-4000-8000-00000000dc03', 'B choice one', 0),
  ('00000000-0000-4000-8000-00000000dd06', '00000000-0000-4000-8000-00000000dc03', 'B choice two', 1);
insert into public.classroom_sessions(id, quiz_id, join_code, status, current_question_id, started_at) values
  ('00000000-0000-4000-8000-00000000de01', '00000000-0000-4000-8000-00000000db01', 'ABC234', 'live', '00000000-0000-4000-8000-00000000dc01', now()),
  ('00000000-0000-4000-8000-00000000de02', '00000000-0000-4000-8000-00000000db02', 'DEF567', 'live', '00000000-0000-4000-8000-00000000dc03', now());
insert into public.classroom_participants(id, session_id, auth_user_id, nickname) values
  ('00000000-0000-4000-8000-00000000df01', '00000000-0000-4000-8000-00000000de01', '00000000-0000-4000-8000-00000000da03', 'Student One'),
  ('00000000-0000-4000-8000-00000000df02', '00000000-0000-4000-8000-00000000de01', '00000000-0000-4000-8000-00000000da04', 'Student Two'),
  ('00000000-0000-4000-8000-00000000df03', '00000000-0000-4000-8000-00000000de02', '00000000-0000-4000-8000-00000000da04', 'Student Two');
insert into public.classroom_responses(session_id, quiz_id, participant_id, question_id, choice_id) values
  ('00000000-0000-4000-8000-00000000de01', '00000000-0000-4000-8000-00000000db01', '00000000-0000-4000-8000-00000000df01', '00000000-0000-4000-8000-00000000dc01', '00000000-0000-4000-8000-00000000dd01'),
  ('00000000-0000-4000-8000-00000000de01', '00000000-0000-4000-8000-00000000db01', '00000000-0000-4000-8000-00000000df02', '00000000-0000-4000-8000-00000000dc01', '00000000-0000-4000-8000-00000000dd02');

-- Constraint checks run as fixture administrator so RLS cannot hide a missing FK.
do $$
begin
  begin
    insert into public.classroom_responses(session_id, quiz_id, participant_id, question_id, choice_id)
    select session_id, quiz_id, participant_id, question_id, choice_id
    from public.classroom_responses where participant_id = '00000000-0000-4000-8000-00000000df01';
    raise exception using errcode = 'XX000', message = 'FAIL: duplicate vote accepted';
  exception when unique_violation then null; end;
  begin
    update public.classroom_responses set choice_id = '00000000-0000-4000-8000-00000000dd03'
    where participant_id = '00000000-0000-4000-8000-00000000df01';
    raise exception using errcode = 'XX000', message = 'FAIL: wrong-question choice accepted';
  exception when foreign_key_violation then null; end;
  begin
    update public.classroom_responses set participant_id = '00000000-0000-4000-8000-00000000df03'
    where participant_id = '00000000-0000-4000-8000-00000000df01';
    raise exception using errcode = 'XX000', message = 'FAIL: wrong-session participant accepted';
  exception when foreign_key_violation then null; end;
  begin
    update public.classroom_responses set quiz_id = '00000000-0000-4000-8000-00000000db02'
    where participant_id = '00000000-0000-4000-8000-00000000df01';
    raise exception using errcode = 'XX000', message = 'FAIL: mismatched session/quiz accepted';
  exception when foreign_key_violation then null; end;
  begin
    update public.classroom_sessions set current_question_id = '00000000-0000-4000-8000-00000000dc03'
    where id = '00000000-0000-4000-8000-00000000de01';
    raise exception using errcode = 'XX000', message = 'FAIL: wrong-quiz current question accepted';
  exception when foreign_key_violation then null; end;
  begin
    insert into public.classroom_participants(session_id, nickname)
    values ('00000000-0000-4000-8000-00000000de01', 'student one');
    raise exception using errcode = 'XX000', message = 'FAIL: duplicate normalized nickname accepted';
  exception when unique_violation then null; end;
  begin
    insert into public.classroom_participants(session_id, auth_user_id, nickname)
    values ('00000000-0000-4000-8000-00000000de01', '00000000-0000-4000-8000-00000000da03', 'Different nickname');
    raise exception using errcode = 'XX000', message = 'FAIL: duplicate identity accepted';
  exception when unique_violation then null; end;
  begin
    insert into public.classroom_sessions(quiz_id, join_code)
    values ('00000000-0000-4000-8000-00000000db01', 'GHJ789');
    raise exception using errcode = 'XX000', message = 'FAIL: second active session accepted';
  exception when unique_violation then null; end;
  begin
    update public.classroom_sessions set join_code = 'ABC234'
    where id = '00000000-0000-4000-8000-00000000de02';
    raise exception using errcode = 'XX000', message = 'FAIL: duplicate join code accepted';
  exception when unique_violation then null; end;
  begin
    update public.classroom_sessions set join_code = 'ABO012'
    where id = '00000000-0000-4000-8000-00000000de02';
    raise exception using errcode = 'XX000', message = 'FAIL: invalid join code accepted';
  exception when check_violation then null; end;
  begin
    update public.classroom_questions set position = -1
    where id = '00000000-0000-4000-8000-00000000dc01';
    raise exception using errcode = 'XX000', message = 'FAIL: negative position accepted';
  exception when check_violation then null; end;
  begin
    update public.classroom_quizzes set title = ' '
    where id = '00000000-0000-4000-8000-00000000db01';
    raise exception using errcode = 'XX000', message = 'FAIL: empty quiz title accepted';
  exception when check_violation then null; end;
end;
$$;

set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000da01', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-00000000da01","role":"authenticated","is_anonymous":false}', true);
do $$
declare target text;
begin
  if (select count(*) from public.classroom_quizzes) <> 1
    or (select count(*) from public.classroom_questions) <> 2
    or (select count(*) from public.classroom_answer_choices) <> 4
    or (select count(*) from public.classroom_sessions) <> 1
    or (select count(*) from public.classroom_participants) <> 2
    or (select count(*) from public.classroom_responses) <> 2 then
    raise exception 'FAIL: host ownership read isolation';
  end if;
  foreach target in array array['classroom_quizzes','classroom_questions','classroom_answer_choices',
    'classroom_sessions','classroom_participants','classroom_responses'] loop
    begin
      execute format('insert into public.%I default values', target);
      raise exception using errcode = 'XX000', message = 'FAIL: raw host insert allowed';
    exception when insufficient_privilege then null; end;
    begin
      execute format('update public.%I set id = id', target);
      raise exception using errcode = 'XX000', message = 'FAIL: raw host update allowed';
    exception when insufficient_privilege then null; end;
    begin
      execute format('delete from public.%I', target);
      raise exception using errcode = 'XX000', message = 'FAIL: raw host delete allowed';
    exception when insufficient_privilege then null; end;
  end loop;
end;
$$;

select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000da02', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-00000000da02","role":"authenticated","is_anonymous":false}', true);
do $$ begin
  if (select count(*) from public.classroom_quizzes) <> 1
    or (select count(*) from public.classroom_questions) <> 1
    or (select count(*) from public.classroom_answer_choices) <> 2
    or (select count(*) from public.classroom_sessions) <> 1
    or (select count(*) from public.classroom_participants) <> 1
    or exists (select 1 from public.classroom_responses) then
    raise exception 'FAIL: second host sees unrelated data';
  end if;
end $$;

select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000da03', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-00000000da03","role":"authenticated","is_anonymous":true}', true);
do $$ begin
  if exists (select 1 from public.classroom_quizzes)
    or (select count(*) from public.classroom_questions) <> 1
    or not exists (select 1 from public.classroom_questions where id = '00000000-0000-4000-8000-00000000dc01')
    or (select count(*) from public.classroom_answer_choices) <> 2
    or (select count(*) from public.classroom_sessions) <> 1
    or (select count(*) from public.classroom_participants) <> 1
    or (select count(*) from public.classroom_responses) <> 1 then
    raise exception 'FAIL: joined student read boundaries/current question';
  end if;
  begin
    update public.classroom_sessions set status = 'ended', ended_at = now();
    raise exception using errcode = 'XX000', message = 'FAIL: student controlled a session';
  exception when insufficient_privilege then null; end;
  begin
    delete from public.classroom_responses;
    raise exception using errcode = 'XX000', message = 'FAIL: student deleted a response';
  exception when insufficient_privilege then null; end;
end $$;

select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000da05', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-00000000da05","role":"authenticated","is_anonymous":true}', true);
do $$ begin
  if exists (select 1 from public.classroom_quizzes)
    or exists (select 1 from public.classroom_questions)
    or exists (select 1 from public.classroom_answer_choices)
    or exists (select 1 from public.classroom_sessions)
    or exists (select 1 from public.classroom_participants)
    or exists (select 1 from public.classroom_responses) then
    raise exception 'FAIL: unjoined anonymous outsider read access';
  end if;
end $$;
reset role;

-- Closing the session removes question/choice access but retains own vote/end state.
update public.classroom_sessions set status = 'ended', ended_at = now()
where id = '00000000-0000-4000-8000-00000000de01';
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000da03', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-00000000da03","role":"authenticated","is_anonymous":true}', true);
do $$ begin
  if exists (select 1 from public.classroom_questions)
    or exists (select 1 from public.classroom_answer_choices)
    or (select count(*) from public.classroom_sessions where status = 'ended') <> 1
    or (select count(*) from public.classroom_responses) <> 1 then
    raise exception 'FAIL: ended student state/history boundaries';
  end if;
end $$;
reset role;

-- Auth identity cleanup must preserve participation and historical votes.
delete from auth.users where id = '00000000-0000-4000-8000-00000000da03';
do $$ begin
  if not exists (select 1 from public.classroom_participants
      where id = '00000000-0000-4000-8000-00000000df01' and auth_user_id is null)
    or not exists (select 1 from public.classroom_responses
      where participant_id = '00000000-0000-4000-8000-00000000df01') then
    raise exception 'FAIL: Auth cleanup removed session history';
  end if;
end $$;

set local role anon;
do $$
declare target text;
begin
  foreach target in array array['classroom_quizzes','classroom_questions','classroom_answer_choices',
    'classroom_sessions','classroom_participants','classroom_responses'] loop
    begin
      execute format('select 1 from public.%I limit 1', target);
      raise exception using errcode = 'XX000', message = 'FAIL: unauthenticated table access';
    exception when insufficient_privilege then null; end;
  end loop;
end;
$$;
reset role;
rollback;
select 'PASS: classroom constraints, owner/student isolation and preserved history; all fixtures rolled back.' as result;
