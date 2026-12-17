-- TEST PROJECT ONLY. Atomic install plus rollback-only fixtures.
begin;
create function public.classroom_join_session(session_code text, student_nickname text)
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
  insert into public.classroom_participants(session_id, auth_user_id, nickname)
    values (target.id, caller, normalized_name);
  return target.id;
end;
$$;
revoke all on function public.classroom_join_session(text, text) from public, anon, authenticated;
grant execute on function public.classroom_join_session(text, text) to authenticated;
savepoint classroom_join_fixtures;
insert into auth.users(id, email, is_anonymous, raw_user_meta_data) values
 ('00000000-0000-4000-8000-00000000fb01', 'join-host@example.invalid', false, '{"name":"Join Host"}'),
 ('00000000-0000-4000-8000-00000000fb02', null, true, '{}'),
 ('00000000-0000-4000-8000-00000000fb03', null, true, '{}');
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fb01', true);
select set_config('classroom.test.join_quiz', public.classroom_save_quiz('{"title":"Joining","questions":[{"prompt":"One?","choices":["Yes","No"]},{"prompt":"Two?","choices":["A","B"]}]}')->>'id', true);
select set_config('classroom.test.join_session', public.classroom_create_session(current_setting('classroom.test.join_quiz')::uuid, 'XYZ789', 1)::text, true);
do $$ begin
 begin
  perform public.classroom_join_session('XYZ789', 'Host pretending student');
  raise exception using errcode = 'XX000', message = 'FAIL: permanent account admitted as student';
 exception when insufficient_privilege then null; end;
end $$;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fb02', true);
do $$ declare sid uuid := current_setting('classroom.test.join_session')::uuid; begin
 if exists (select 1 from public.classroom_sessions where id = sid) then raise exception 'FAIL: unjoined session visible'; end if;
 if public.classroom_join_session(' xyz789 ', '  Alex  ') <> sid then raise exception 'FAIL: admission'; end if;
 if public.classroom_join_session('XYZ789', 'Different name') <> sid then raise exception 'FAIL: retry'; end if;
 if (select count(*) from public.classroom_participants where session_id = sid) <> 1
 or not exists (select 1 from public.classroom_participants where session_id = sid and nickname = 'Alex') then raise exception 'FAIL: duplicate or renamed participant'; end if;
 if not exists (select 1 from public.classroom_sessions where id = sid) then raise exception 'FAIL: joined session hidden'; end if;
 if exists (select 1 from public.classroom_questions) then raise exception 'FAIL: lobby questions visible'; end if;
 begin
  perform public.classroom_join_session('BAD', 'Alex');
  raise exception using errcode = 'XX000', message = 'FAIL: invalid code';
 exception when invalid_parameter_value then null; end;
 begin
  perform public.classroom_join_session('XYZ789', repeat('x', 41));
  raise exception using errcode = 'XX000', message = 'FAIL: nickname limit';
 exception when invalid_parameter_value then null; end;
 begin
  insert into public.classroom_participants(session_id, auth_user_id, nickname) values (sid, auth.uid(), 'Injected');
  raise exception using errcode = 'XX000', message = 'FAIL: raw participant insert';
 exception when insufficient_privilege then null; end;
end $$;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fb03', true);
do $$ begin
 begin
  perform public.classroom_join_session('XYZ789', ' aLeX ');
  raise exception using errcode = 'XX000', message = 'FAIL: duplicate nickname';
 exception when unique_violation then null; end;
 if exists (select 1 from public.classroom_participants) then raise exception 'FAIL: another student visible'; end if;
 begin
  perform public.classroom_join_session('AAA234', 'Someone');
  raise exception using errcode = 'XX000', message = 'FAIL: missing code';
 exception when invalid_parameter_value then null; end;
end $$;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fb01', true);
select public.classroom_start_session(current_setting('classroom.test.join_session')::uuid, 0);
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fb02', true);
do $$ begin
 if (select count(*) from public.classroom_questions) <> 1 then raise exception 'FAIL: current question isolation'; end if;
 if (select count(*) from public.classroom_answer_choices) <> 2 then raise exception 'FAIL: current choices isolation'; end if;
end $$;
-- Fresh late join while live, then a third fresh identity denied after ending.
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fb03', true);
select public.classroom_join_session('XYZ789', 'Blair');
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fb01', true);
select public.classroom_end_session(current_setting('classroom.test.join_session')::uuid, 1);
reset role;
insert into auth.users(id, is_anonymous, raw_user_meta_data) values ('00000000-0000-4000-8000-00000000fb04', true, '{"is_anonymous":false,"role":"host"}');
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fb04', true);
do $$ begin
 begin
  perform public.classroom_join_session('XYZ789', 'New arrival');
  raise exception using errcode = 'XX000', message = 'FAIL: ended session admission';
 exception when invalid_parameter_value then null; end;
end $$;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000fb02', true);
do $$ begin
 if public.classroom_join_session('XYZ789', 'Alex') <> current_setting('classroom.test.join_session')::uuid then raise exception 'FAIL: ended membership restore'; end if;
 if exists (select 1 from public.classroom_questions) then raise exception 'FAIL: ended questions visible'; end if;
end $$;
reset role;
set local role anon;
do $$ begin
 begin
  perform public.classroom_join_session('XYZ789', 'Logged out');
  raise exception using errcode = 'XX000', message = 'FAIL: logged out admission';
 exception when insufficient_privilege then null; end;
end $$;
reset role;
rollback to savepoint classroom_join_fixtures;
release savepoint classroom_join_fixtures;
notify pgrst, 'reload schema';
commit;
select 'PASS: student joining installed and tested; all test fixtures rolled back.' as result;
