-- TEST PROJECT ONLY: classroom-test. Original Project 1 regression; synthetic fixtures roll back.
-- Run AFTER the migration in the Supabase SQL Editor as postgres.
-- Tests use disposable fixtures inside a transaction and always ROLLBACK.
-- If a test raises an error, stop and share that error; do not remove checks.
begin;

insert into auth.users(id, email, raw_user_meta_data) values
  ('00000000-0000-4000-8000-000000000a01', 'kanban-owner-test@example.invalid', '{"name":"Test Owner"}'),
  ('00000000-0000-4000-8000-000000000a02', 'kanban-member-test@example.invalid', '{"name":"Test Member"}'),
  ('00000000-0000-4000-8000-000000000a03', 'kanban-outsider-test@example.invalid', '{"name":"Test Outsider"}');

do $$ begin
  if (select count(*) from public.users where email like 'kanban-%-test@example.invalid') <> 3 then
    raise exception 'FAIL: Auth profile creation';
  end if;
end $$;

update auth.users set raw_user_meta_data = '{"name":"Updated Owner"}'
where id = '00000000-0000-4000-8000-000000000a01';
do $$ begin
  if (select name from public.users where id = '00000000-0000-4000-8000-000000000a01') <> 'Updated Owner' then
    raise exception 'FAIL: Auth profile synchronization';
  end if;
end $$;

insert into public.boards(id, name, owner_id) values
  ('00000000-0000-4000-8000-000000000b01', 'Shared test board', '00000000-0000-4000-8000-000000000a01'),
  ('00000000-0000-4000-8000-000000000b02', 'Other test board', '00000000-0000-4000-8000-000000000a03');
insert into public.board_members(board_id, user_id, role) values
  ('00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-000000000a01', 'owner'),
  ('00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-000000000a02', 'member'),
  ('00000000-0000-4000-8000-000000000b02', '00000000-0000-4000-8000-000000000a03', 'owner');
insert into public.columns(id, board_id, title, position) values
  ('00000000-0000-4000-8000-000000000c01', '00000000-0000-4000-8000-000000000b01', 'To Do', 0),
  ('00000000-0000-4000-8000-000000000c02', '00000000-0000-4000-8000-000000000b01', 'In Progress', 1),
  ('00000000-0000-4000-8000-000000000c03', '00000000-0000-4000-8000-000000000b01', 'Done', 2),
  ('00000000-0000-4000-8000-000000000c04', '00000000-0000-4000-8000-000000000b02', 'To Do', 0);
insert into public.cards(id, column_id, title, description, assignee_id, due_date, position)
values ('00000000-0000-4000-8000-000000000d01', '00000000-0000-4000-8000-000000000c01',
  'Test task', 'Disposable security fixture', '00000000-0000-4000-8000-000000000a02', '2026-12-17', 0);

-- Validate deferred owner/membership constraints before permission tests.
set constraints all immediate;

do $$ begin
  if (select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relname in ('users','boards','board_members','columns','cards')
      and c.relkind = 'r' and c.relrowsecurity) <> 5
  then raise exception 'FAIL: five tables must all have RLS enabled'; end if;
  begin
    insert into public.board_members values
      ('00000000-0000-4000-8000-000000000b01', '00000000-0000-4000-8000-000000000a02', 'member');
    raise exception using errcode = 'XX000', message = 'FAIL: duplicate membership accepted';
  exception when unique_violation then null; end;
  begin
    insert into public.columns(board_id, title, position) values
      ('00000000-0000-4000-8000-000000000b01', 'Duplicate position', 0);
    raise exception using errcode = 'XX000', message = 'FAIL: duplicate column position accepted';
  exception when unique_violation then null; end;
  begin
    insert into public.columns(board_id, title, position) values
      ('00000000-0000-4000-8000-000000000b01', 'Negative position', -1);
    raise exception using errcode = 'XX000', message = 'FAIL: negative position accepted';
  exception when check_violation then null; end;
  begin
    update public.cards set description = ' ' where id = '00000000-0000-4000-8000-000000000d01';
    raise exception using errcode = 'XX000', message = 'FAIL: blank description accepted';
  exception when check_violation then null; end;
  begin
    update public.cards set due_date = null where id = '00000000-0000-4000-8000-000000000d01';
    raise exception using errcode = 'XX000', message = 'FAIL: missing due date accepted';
  exception when not_null_violation then null; end;
  begin
    insert into public.cards(column_id, title, description, assignee_id, due_date, position)
    select column_id, title, description, assignee_id, due_date, position from public.cards
    where id = '00000000-0000-4000-8000-000000000d01';
    raise exception using errcode = 'XX000', message = 'FAIL: duplicate card position accepted';
  exception when unique_violation then null; end;
  begin
    insert into public.columns(board_id, title, position)
    values ('00000000-0000-4000-8000-000000000b99', 'Missing board', 0);
    raise exception using errcode = 'XX000', message = 'FAIL: missing parent accepted';
  exception when foreign_key_violation then null; end;
  begin
    update public.cards set assignee_id = '00000000-0000-4000-8000-000000000a03'
      where id = '00000000-0000-4000-8000-000000000d01';
    raise exception using errcode = 'XX000', message = 'FAIL: foreign-board assignee accepted';
  exception when raise_exception then
    if sqlerrm <> 'Assignee must belong to this board' then raise; end if;
  end;
  begin
    delete from public.board_members
      where board_id = '00000000-0000-4000-8000-000000000b01'
        and user_id = '00000000-0000-4000-8000-000000000a02';
    raise exception using errcode = 'XX000', message = 'FAIL: assigned member removed without reassignment';
  exception when raise_exception then
    if sqlerrm <> 'Reassign tasks before removing their board member' then raise; end if;
  end;
  begin
    delete from public.board_members
      where board_id = '00000000-0000-4000-8000-000000000b01' and role = 'owner';
    raise exception using errcode = 'XX000', message = 'FAIL: owner membership removed';
  exception when raise_exception then
    if sqlerrm <> 'Board must have exactly one owner membership matching owner_id' then raise; end if;
  end;
  begin
    update public.boards set owner_id = '00000000-0000-4000-8000-000000000a02'
      where id = '00000000-0000-4000-8000-000000000b01';
    raise exception using errcode = 'XX000', message = 'FAIL: ownership transfer accepted';
  exception when raise_exception then
    if sqlerrm <> 'Ownership transfer is not supported' then raise; end if;
  end;
end $$;

-- Simulate Supabase's database role and JWT subject, not the postgres bypass role.
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000a01', true);
do $$ begin
  if (select count(*) from public.boards) <> 1
    or (select count(*) from public.columns) <> 3
    or (select count(*) from public.cards) <> 1
    or (select count(*) from public.board_members) <> 2
    or (select count(*) from public.users) <> 2
  then raise exception 'FAIL: owner read isolation'; end if;
  begin
    insert into public.boards(name, owner_id) values ('Raw write', auth.uid());
    raise exception 'FAIL: owner raw insert allowed';
  exception when insufficient_privilege then null; end;
end $$;

select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000a02', true);
do $$ begin
  if (select count(*) from public.boards) <> 1
    or (select count(*) from public.cards) <> 1
    or (select count(*) from public.users) <> 2
  then raise exception 'FAIL: teammate read access'; end if;
  begin
    update public.board_members set role = 'owner' where user_id = auth.uid();
    raise exception 'FAIL: teammate role escalation allowed';
  exception when insufficient_privilege then null; end;
  begin
    delete from public.cards;
    raise exception 'FAIL: raw card delete allowed';
  exception when insufficient_privilege then null; end;
end $$;

select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000a03', true);
do $$ begin
  if exists (select 1 from public.boards where id = '00000000-0000-4000-8000-000000000b01')
    or exists (select 1 from public.columns where board_id = '00000000-0000-4000-8000-000000000b01')
    or exists (select 1 from public.cards)
    or exists (select 1 from public.board_members where board_id = '00000000-0000-4000-8000-000000000b01')
    or (select count(*) from public.users) <> 1
  then raise exception 'FAIL: outsider read isolation'; end if;
  begin
    insert into public.board_members values
      ('00000000-0000-4000-8000-000000000b01', auth.uid(), 'member');
    raise exception 'FAIL: outsider self-invitation allowed';
  exception when insufficient_privilege then null; end;
end $$;

reset role;
set local role anon;
do $$ begin
  begin
    perform 1 from public.boards;
    raise exception 'FAIL: anonymous table access allowed';
  exception when insufficient_privilege then null; end;
end $$;
reset role;

-- Confirm board deletion removes its children without removing user profiles.
delete from public.boards where id = '00000000-0000-4000-8000-000000000b01';
do $$ begin
  if exists (select 1 from public.columns where board_id = '00000000-0000-4000-8000-000000000b01')
    or exists (select 1 from public.board_members where board_id = '00000000-0000-4000-8000-000000000b01')
    or exists (select 1 from public.cards where id = '00000000-0000-4000-8000-000000000d01')
    or not exists (select 1 from public.users where id = '00000000-0000-4000-8000-000000000a01')
  then raise exception 'FAIL: deletion cascade'; end if;
end $$;

rollback;
select 'PASS: Stage 4 security and integrity checks; all fixtures rolled back.' as result;
