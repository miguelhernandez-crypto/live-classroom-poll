-- TEST PROJECT ONLY: classroom-test. Original Project 1 regression; synthetic fixtures roll back.
-- Run after the Stage 6 migration as postgres. Run the ENTIRE file.
-- Disposable test records are rolled back; existing data is preserved.
begin;
insert into auth.users(id, email, raw_user_meta_data) values
  ('00000000-0000-4000-8000-000000000601', 'board-owner-test@example.invalid', '{"name":"Board Owner Test"}'),
  ('00000000-0000-4000-8000-000000000602', 'board-member-test@example.invalid', '{"name":"Board Member Test"}'),
  ('00000000-0000-4000-8000-000000000603', 'board-outsider-test@example.invalid', '{"name":"Board Outsider Test"}');

set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000601', true);
select set_config('kanban_test.board_id', public.create_board('  First project  ')::text, true);
select public.create_board('Second project');

do $$
declare target uuid := current_setting('kanban_test.board_id')::uuid;
begin
  if (select count(*) from public.boards) <> 2 then raise exception 'FAIL: multiple boards'; end if;
  if (select name from public.boards where id = target) <> 'First project' then raise exception 'FAIL: trimmed name'; end if;
  if (select array_agg(title order by position) from public.columns where board_id = target)
    is distinct from array['To Do', 'In Progress', 'Done']::text[]
  then raise exception 'FAIL: default column titles/order'; end if;
  if (select array_agg(position order by position) from public.columns where board_id = target)
    is distinct from array[0, 1, 2]
  then raise exception 'FAIL: default column positions'; end if;
  if not exists (select 1 from public.board_members
    where board_id = target and user_id = auth.uid() and role = 'owner')
  then raise exception 'FAIL: owner membership'; end if;
  begin
    perform public.create_board(' ');
    raise exception using errcode = 'XX000', message = 'FAIL: blank name accepted';
  exception when invalid_parameter_value then null; end;
  begin
    perform public.create_board(repeat('x', 101));
    raise exception using errcode = 'XX000', message = 'FAIL: oversized name accepted';
  exception when invalid_parameter_value then null; end;
  if (select count(*) from public.boards) <> 2
    or (select count(*) from public.columns) <> 6
  then raise exception 'FAIL: rejected creation left partial data'; end if;
  perform public.rename_board(target, 'Renamed project');
  if (select name from public.boards where id = target) <> 'Renamed project'
  then raise exception 'FAIL: owner rename'; end if;
end $$;

reset role;
-- Privileged fixture setup only, not an invitation feature.
insert into public.board_members(board_id, user_id, role)
values (current_setting('kanban_test.board_id')::uuid, '00000000-0000-4000-8000-000000000602', 'member');
insert into public.cards(column_id, title, description, assignee_id, due_date, position)
select id, 'Disposable task', 'Checks the board deletion cascade',
  '00000000-0000-4000-8000-000000000602', '2026-12-17', 0
from public.columns where board_id = current_setting('kanban_test.board_id')::uuid and position = 0;
set constraints all immediate;

set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000602', true);
do $$
declare target uuid := current_setting('kanban_test.board_id')::uuid;
begin
  if (select count(*) from public.boards) <> 1 then raise exception 'FAIL: member board visibility'; end if;
  begin
    perform public.rename_board(target, 'Unauthorized rename');
    raise exception 'FAIL: member rename allowed';
  exception when insufficient_privilege then null; end;
  begin
    perform public.delete_board(target);
    raise exception 'FAIL: member delete allowed';
  exception when insufficient_privilege then null; end;
end $$;

select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000603', true);
do $$
declare target uuid := current_setting('kanban_test.board_id')::uuid;
begin
  if exists (select 1 from public.boards) or exists (select 1 from public.columns)
    or exists (select 1 from public.cards) then raise exception 'FAIL: outsider read allowed'; end if;
  begin
    perform public.rename_board(target, 'Outsider rename');
    raise exception 'FAIL: outsider rename allowed';
  exception when insufficient_privilege then null; end;
  begin
    perform public.delete_board(target);
    raise exception 'FAIL: outsider delete allowed';
  exception when insufficient_privilege then null; end;
end $$;

reset role;
set local role anon;
do $$ begin
  begin
    perform public.create_board('Anonymous board');
    raise exception 'FAIL: anonymous creation allowed';
  exception when insufficient_privilege then null; end;
end $$;
reset role;

set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000601', true);
select public.delete_board(current_setting('kanban_test.board_id')::uuid);
reset role;
do $$
declare target uuid := current_setting('kanban_test.board_id')::uuid;
begin
  if exists (select 1 from public.boards where id = target)
    or exists (select 1 from public.columns where board_id = target)
    or exists (select 1 from public.board_members where board_id = target)
    or exists (select 1 from public.cards where title = 'Disposable task'
      and assignee_id = '00000000-0000-4000-8000-000000000602')
  then raise exception 'FAIL: board deletion cascade'; end if;
end $$;

rollback;
select 'PASS: Stage 6 board creation, permissions and deletion; all fixtures rolled back.' as result;
