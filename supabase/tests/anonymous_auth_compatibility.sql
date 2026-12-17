-- TEST PROJECT ONLY: classroom-test, after baseline and compatibility migration.
-- SQL role simulation, NOT a provider-issued JWT/API integration test.
-- Run the COMPLETE file. Synthetic fixtures are rolled back; no settings change.
begin;

insert into auth.users(id, email, is_anonymous, raw_user_meta_data) values
  ('00000000-0000-4000-8000-00000000ce01', null, true,
    '{"name":"Guest","role":"host","is_anonymous":false}'),
  ('00000000-0000-4000-8000-00000000ce02', 'compat-host@example.invalid', false,
    '{"name":"Compatibility Host","is_anonymous":true}');

do $$
begin
  if exists (select 1 from public.users where id = '00000000-0000-4000-8000-00000000ce01') then
    raise exception 'FAIL: anonymous identity created a Kanban profile';
  end if;
  if not exists (select 1 from public.users
    where id = '00000000-0000-4000-8000-00000000ce02'
      and email = 'compat-host@example.invalid' and name = 'Compatibility Host') then
    raise exception 'FAIL: permanent email profile creation changed';
  end if;
  begin
    insert into auth.users(id, email, is_anonymous, raw_user_meta_data)
    values ('00000000-0000-4000-8000-00000000ce03', null, false, '{}');
    raise exception using errcode = 'XX000', message = 'FAIL: permanent identity without email accepted';
  exception when raise_exception then
    if sqlerrm <> 'This application requires an email address' then raise; end if;
  end;
end;
$$;

update auth.users set raw_user_meta_data = '{"name":"Changed Guest","role":"owner"}'
where id = '00000000-0000-4000-8000-00000000ce01';
update auth.users set email = 'updated-host@example.invalid',
  raw_user_meta_data = '{"name":"Updated Host"}'
where id = '00000000-0000-4000-8000-00000000ce02';

do $$
begin
  if exists (select 1 from public.users where id = '00000000-0000-4000-8000-00000000ce01') then
    raise exception 'FAIL: anonymous metadata update created a profile';
  end if;
  if not exists (select 1 from public.users
    where id = '00000000-0000-4000-8000-00000000ce02'
      and email = 'updated-host@example.invalid' and name = 'Updated Host') then
    raise exception 'FAIL: permanent profile synchronization changed';
  end if;
  if has_function_privilege('authenticated', 'private.sync_auth_profile()', 'EXECUTE')
    or has_function_privilege('anon', 'private.sync_auth_profile()', 'EXECUTE') then
    raise exception 'FAIL: trigger function execution permissions expanded';
  end if;
end;
$$;

-- Exercise the ORIGINAL board RPC with a permanent identity first.
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000ce02', true);
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-00000000ce02","role":"authenticated","is_anonymous":false}', true);
select set_config('classroom.test.board', public.create_board('Compatibility fixture')::text, true);

do $$
begin
  if (select count(*) from public.boards) <> 1
    or (select count(*) from public.columns) <> 3 then
    raise exception 'FAIL: existing permanent-host board workflow changed';
  end if;
end;
$$;

-- Anonymous Auth users have the authenticated DB role; test that exact case.
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000ce01', true);
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-00000000ce01","role":"authenticated","is_anonymous":true}', true);

do $$
begin
  if exists (select 1 from public.users)
    or exists (select 1 from public.boards)
    or exists (select 1 from public.board_members)
    or exists (select 1 from public.columns)
    or exists (select 1 from public.cards) then
    raise exception 'FAIL: anonymous identity can read Kanban data';
  end if;
  begin
    insert into public.users(id, email, name)
    values (auth.uid(), 'guest@example.invalid', 'Guest');
    raise exception using errcode = 'XX000', message = 'FAIL: anonymous identity can create its profile';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.create_board('Unauthorized guest board');
    raise exception using errcode = 'XX000', message = 'FAIL: anonymous identity can create a board';
  exception when foreign_key_violation or insufficient_privilege then null;
  end;
  begin
    perform public.rename_board(current_setting('classroom.test.board')::uuid, 'Unauthorized rename');
    raise exception using errcode = 'XX000', message = 'FAIL: anonymous identity can rename a host board';
  exception when insufficient_privilege then null;
  end;
end;
$$;
reset role;

-- Backward compatibility if an anonymous identity later becomes permanent.
update auth.users set email = 'converted-guest@example.invalid', is_anonymous = false
where id = '00000000-0000-4000-8000-00000000ce01';
do $$
begin
  if not exists (select 1 from public.users
    where id = '00000000-0000-4000-8000-00000000ce01'
      and email = 'converted-guest@example.invalid') then
    raise exception 'FAIL: converted permanent identity cannot synchronize profile';
  end if;
  if not exists (select 1 from public.boards
    where id = current_setting('classroom.test.board')::uuid and name = 'Compatibility fixture') then
    raise exception 'FAIL: anonymous mutation damaged host data';
  end if;
end;
$$;

rollback;
select 'PASS: guest isolation and permanent profile compatibility; all fixtures rolled back.' as result;
