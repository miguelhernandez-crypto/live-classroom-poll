-- TEST PROJECT ONLY: classroom-test. Original Project 1 regression; synthetic fixtures roll back.
-- Run the ENTIRE file after the Stage 7 migration, as postgres.
-- All fixture records and attempted changes are rolled back.
begin;
insert into auth.users(id, email, raw_user_meta_data) values
  ('00000000-0000-4000-8000-000000000701', 'column-owner-test@example.invalid', '{"name":"Column Owner"}'),
  ('00000000-0000-4000-8000-000000000702', 'column-member-test@example.invalid', '{"name":"Column Member"}'),
  ('00000000-0000-4000-8000-000000000703', 'column-outsider-test@example.invalid', '{"name":"Column Outsider"}');
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000701', true);
select set_config('kanban_test.board_id', public.create_board('Column test board')::text, true);
select set_config('kanban_test.other_board', public.create_board('Other column test board')::text, true);
select set_config('kanban_test.column_id', public.add_column(current_setting('kanban_test.board_id')::uuid, ' Review ')::text, true);
select public.add_column(current_setting('kanban_test.board_id')::uuid, 'Blocked');

reset role;
insert into public.board_members(board_id, user_id, role)
values (current_setting('kanban_test.board_id')::uuid, '00000000-0000-4000-8000-000000000702', 'member');
insert into public.cards(column_id, title, description, assignee_id, due_date, position)
values (current_setting('kanban_test.column_id')::uuid, 'Column rename fixture',
  'Must remain attached after renaming', '00000000-0000-4000-8000-000000000701', '2026-12-17', 0);
set constraints all immediate;

set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000701', true);
do $$
declare
  target uuid := current_setting('kanban_test.board_id')::uuid;
  col uuid := current_setting('kanban_test.column_id')::uuid;
  invalid_title text;
  other_column uuid;
begin
  if (select array_agg(title order by position) from public.columns where board_id = target)
    is distinct from array['To Do','In Progress','Done','Review','Blocked']::text[]
  then raise exception 'FAIL: appended titles or trimmed input'; end if;
  if (select array_agg(position order by position) from public.columns where board_id = target)
    is distinct from array[0,1,2,3,4]
  then raise exception 'FAIL: appended positions'; end if;
  perform public.rename_column(target, col, ' Quality Review ');
  if not exists (select 1 from public.columns where id = col and title = 'Quality Review' and position = 3)
    or not exists (select 1 from public.cards where column_id = col and title = 'Column rename fixture')
  then raise exception 'FAIL: rename lost identity, position or task'; end if;
  foreach invalid_title in array array[null::text, ' ', repeat('x',101)] loop
    begin
      perform public.add_column(target, invalid_title);
      raise exception using errcode = 'XX000', message = 'FAIL: invalid add title accepted';
    exception when invalid_parameter_value then null; end;
    begin
      perform public.rename_column(target, col, invalid_title);
      raise exception using errcode = 'XX000', message = 'FAIL: invalid rename title accepted';
    exception when invalid_parameter_value then null; end;
  end loop;
  if (select count(*) from public.columns where board_id = target) <> 5
  then raise exception 'FAIL: invalid additions left records'; end if;
  select id into other_column from public.columns
    where board_id = current_setting('kanban_test.other_board')::uuid and position = 0;
  begin
    perform public.rename_column(target, other_column, 'Wrong board');
    raise exception 'FAIL: mismatched board/column accepted';
  exception when insufficient_privilege then null; end;
end $$;

-- Teammates can read columns but may not change them.
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000702', true);
do $$ begin
  if (select count(*) from public.columns) <> 5 then raise exception 'FAIL: teammate visibility'; end if;
  begin
    perform public.add_column(current_setting('kanban_test.board_id')::uuid, 'Unauthorized');
    raise exception 'FAIL: member added column';
  exception when insufficient_privilege then null; end;
  begin
    perform public.rename_column(current_setting('kanban_test.board_id')::uuid,
      current_setting('kanban_test.column_id')::uuid, 'Unauthorized');
    raise exception 'FAIL: member renamed column';
  exception when insufficient_privilege then null; end;
end $$;

select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000703', true);
do $$ begin
  if exists (select 1 from public.columns) then raise exception 'FAIL: outsider read columns'; end if;
  begin
    perform public.add_column(current_setting('kanban_test.board_id')::uuid, 'Unauthorized');
    raise exception 'FAIL: outsider added column';
  exception when insufficient_privilege then null; end;
  begin
    perform public.rename_column(current_setting('kanban_test.board_id')::uuid,
      current_setting('kanban_test.column_id')::uuid, 'Unauthorized');
    raise exception 'FAIL: outsider renamed column';
  exception when insufficient_privilege then null; end;
end $$;

reset role;
set local role anon;
do $$ begin
  begin
    perform public.add_column(current_setting('kanban_test.board_id')::uuid, 'Anonymous');
    raise exception 'FAIL: anonymous added column';
  exception when insufficient_privilege then null; end;
end $$;
reset role;
rollback;
select 'PASS: Stage 7 column creation, renaming and permissions; all fixtures rolled back.' as result;
