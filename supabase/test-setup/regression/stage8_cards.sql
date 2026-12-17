-- TEST PROJECT ONLY: classroom-test. Original Project 1 regression; synthetic fixtures roll back.
-- Run the ENTIRE file as postgres after the Stage 8 migration.
-- All fixture records and changes are rolled back.
begin;
insert into auth.users(id,email,raw_user_meta_data) values
  ('00000000-0000-4000-8000-000000000801','card-owner-test@example.invalid','{"name":"Card Owner"}'),
  ('00000000-0000-4000-8000-000000000802','card-member-test@example.invalid','{"name":"Card Member"}'),
  ('00000000-0000-4000-8000-000000000803','card-outsider-test@example.invalid','{"name":"Card Outsider"}');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000801',true);
select set_config('kanban_test.board_id',public.create_board('Task test board')::text,true);
select set_config('kanban_test.other_board',public.create_board('Other task test board')::text,true);
select set_config('kanban_test.column_id',id::text,true) from public.columns
  where board_id=current_setting('kanban_test.board_id')::uuid and position=0;
select set_config('kanban_test.other_column',id::text,true) from public.columns
  where board_id=current_setting('kanban_test.other_board')::uuid and position=0;
reset role;
insert into public.board_members values
  (current_setting('kanban_test.board_id')::uuid,'00000000-0000-4000-8000-000000000802','member');
set constraints all immediate;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000802',true);
select set_config('kanban_test.first_card',public.create_card(current_setting('kanban_test.board_id')::uuid,
  current_setting('kanban_test.column_id')::uuid,' First task ',' Description ',auth.uid(),'2026-12-17')::text,true);
select set_config('kanban_test.middle_card',public.create_card(current_setting('kanban_test.board_id')::uuid,
  current_setting('kanban_test.column_id')::uuid,'Middle task','Description',auth.uid(),'2026-12-17')::text,true);
select set_config('kanban_test.last_card',public.create_card(current_setting('kanban_test.board_id')::uuid,
  current_setting('kanban_test.column_id')::uuid,'Last task','Description',auth.uid(),'2026-12-17')::text,true);

do $$
declare
  board uuid:=current_setting('kanban_test.board_id')::uuid;
  col uuid:=current_setting('kanban_test.column_id')::uuid;
  card uuid:=current_setting('kanban_test.first_card')::uuid;
begin
  if (select array_agg(position order by position) from public.cards where column_id=col)
    is distinct from array[0,1,2] then raise exception 'FAIL: append positions'; end if;
  if not exists(select 1 from public.cards where id=card and title='First task' and description='Description')
    then raise exception 'FAIL: card create/read or trimmed text'; end if;
  perform public.update_card(board,card,'Updated task','Updated description',
    '00000000-0000-4000-8000-000000000801','2024-02-29');
  if not exists(select 1 from public.cards where id=card and title='Updated task'
    and description='Updated description' and assignee_id='00000000-0000-4000-8000-000000000801'
    and due_date='2024-02-29' and column_id=col and position=0)
    then raise exception 'FAIL: member update, assignment or date'; end if;
  begin
    perform public.create_card(board,col,' ','Description',auth.uid(),'2026-12-17');
    raise exception using errcode='XX000',message='FAIL: blank title accepted';
  exception when invalid_parameter_value then null; end;
  begin
    perform public.create_card(board,col,'Title',repeat('x',5001),auth.uid(),'2026-12-17');
    raise exception using errcode='XX000',message='FAIL: oversized description accepted';
  exception when invalid_parameter_value then null; end;
  begin
    perform public.update_card(board,card,'Title','Description',auth.uid(),null);
    raise exception using errcode='XX000',message='FAIL: missing due date accepted';
  exception when invalid_parameter_value then null; end;
  begin
    perform public.update_card(board,card,'Title','Description','00000000-0000-4000-8000-000000000803','2026-12-17');
    raise exception using errcode='XX000',message='FAIL: foreign-board assignee accepted';
  exception when raise_exception then
    if sqlerrm<>'Assignee must belong to this board' then raise; end if;
  end;
  begin
    perform public.create_card(board,current_setting('kanban_test.other_column')::uuid,'Title','Description',auth.uid(),'2026-12-17');
    raise exception 'FAIL: mismatched board and column accepted';
  exception when insufficient_privilege then null; end;
  begin
    perform public.update_card(current_setting('kanban_test.other_board')::uuid,card,'Title','Description',auth.uid(),'2026-12-17');
    raise exception 'FAIL: mismatched board and task accepted';
  exception when insufficient_privilege then null; end;
  perform public.delete_card(board,current_setting('kanban_test.middle_card')::uuid);
  if (select array_agg(id order by position) from public.cards where column_id=col)
    is distinct from array[card,current_setting('kanban_test.last_card')::uuid]
    or (select array_agg(position order by position) from public.cards where column_id=col)
    is distinct from array[0,1]
    then raise exception 'FAIL: member deletion and position compaction'; end if;
end $$;

select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000801',true);
select public.update_card(current_setting('kanban_test.board_id')::uuid,current_setting('kanban_test.first_card')::uuid,
  'Owner edited member task','Owner description',auth.uid(),'2026-12-17');

select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000803',true);
do $$ begin
  if exists(select 1 from public.cards) then raise exception 'FAIL: outsider read task'; end if;
  begin
    perform public.create_card(current_setting('kanban_test.board_id')::uuid,current_setting('kanban_test.column_id')::uuid,'Title','Description',auth.uid(),'2026-12-17');
    raise exception 'FAIL: outsider create';
  exception when insufficient_privilege then null; end;
  begin
    perform public.update_card(current_setting('kanban_test.board_id')::uuid,current_setting('kanban_test.first_card')::uuid,'Title','Description',auth.uid(),'2026-12-17');
    raise exception 'FAIL: outsider update';
  exception when insufficient_privilege then null; end;
  begin
    perform public.delete_card(current_setting('kanban_test.board_id')::uuid,current_setting('kanban_test.first_card')::uuid);
    raise exception 'FAIL: outsider delete';
  exception when insufficient_privilege then null; end;
end $$;
reset role;
set local role anon;
do $$ begin
  begin
    perform public.delete_card(current_setting('kanban_test.board_id')::uuid,current_setting('kanban_test.first_card')::uuid);
    raise exception 'FAIL: anonymous mutation';
  exception when insufficient_privilege then null; end;
end $$;
reset role;
rollback;
select 'PASS: Stage 8 task CRUD, assignment, dates and permissions; all fixtures rolled back.' as result;
