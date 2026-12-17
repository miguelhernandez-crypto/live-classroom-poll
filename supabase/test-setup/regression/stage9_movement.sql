-- TEST PROJECT ONLY: classroom-test. Original Project 1 regression; synthetic fixtures roll back.
-- Run the ENTIRE file as postgres after the Stage 9 migration.
begin;
insert into auth.users(id,email,raw_user_meta_data) values
 ('00000000-0000-4000-8000-000000000901','move-owner-test@example.invalid','{"name":"Move Owner"}'),
 ('00000000-0000-4000-8000-000000000902','move-member-test@example.invalid','{"name":"Move Member"}'),
 ('00000000-0000-4000-8000-000000000903','move-outsider-test@example.invalid','{"name":"Move Outsider"}');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000901',true);
select set_config('kanban_test.board',public.create_board('Movement test')::text,true);
select set_config('kanban_test.other',public.create_board('Other movement test')::text,true);
select set_config('kanban_test.todo',id::text,true) from public.columns where board_id=current_setting('kanban_test.board')::uuid and position=0;
select set_config('kanban_test.doing',id::text,true) from public.columns where board_id=current_setting('kanban_test.board')::uuid and position=1;
select set_config('kanban_test.done',id::text,true) from public.columns where board_id=current_setting('kanban_test.board')::uuid and position=2;
select set_config('kanban_test.foreign',id::text,true) from public.columns where board_id=current_setting('kanban_test.other')::uuid and position=0;
reset role;
insert into public.board_members values(current_setting('kanban_test.board')::uuid,'00000000-0000-4000-8000-000000000902','member');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000901',true);
select set_config('kanban_test.a',public.create_card(current_setting('kanban_test.board')::uuid,current_setting('kanban_test.todo')::uuid,'A','Preserve metadata','00000000-0000-4000-8000-000000000902','2026-12-17')::text,true);
select set_config('kanban_test.b',public.create_card(current_setting('kanban_test.board')::uuid,current_setting('kanban_test.todo')::uuid,'B','Preserve metadata','00000000-0000-4000-8000-000000000902','2026-12-17')::text,true);
select set_config('kanban_test.c',public.create_card(current_setting('kanban_test.board')::uuid,current_setting('kanban_test.todo')::uuid,'C','Preserve metadata','00000000-0000-4000-8000-000000000902','2026-12-17')::text,true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000902',true);
do $$
declare
 board uuid:=current_setting('kanban_test.board')::uuid;
 todo uuid:=current_setting('kanban_test.todo')::uuid;
 doing uuid:=current_setting('kanban_test.doing')::uuid;
 done_col uuid:=current_setting('kanban_test.done')::uuid;
 a uuid:=current_setting('kanban_test.a')::uuid;
 b uuid:=current_setting('kanban_test.b')::uuid;
 c uuid:=current_setting('kanban_test.c')::uuid;
begin
 perform public.move_card(board,a,todo,todo,2,array[a,b,c],array[a,b,c]);
 if (select array_agg(id order by position) from public.cards where column_id=todo) is distinct from array[b,c,a]
 then raise exception 'FAIL: reorder within column'; end if;
 perform public.move_card(board,c,todo,doing,0,array[b,c,a],'{}'::uuid[]);
 perform public.move_card(board,b,todo,doing,0,array[b,a],array[c]);
 if (select array_agg(id order by position) from public.cards where column_id=doing) is distinct from array[b,c]
 then raise exception 'FAIL: insert into populated destination'; end if;
 perform public.move_card(board,c,doing,done_col,0,array[b,c],'{}'::uuid[]);
 perform public.move_card(board,a,todo,done_col,1,array[a],array[c]);
 if exists(select 1 from public.cards where column_id=todo)
 then raise exception 'FAIL: emptying source column'; end if;
 begin
  perform public.move_card(board,a,done_col,todo,0,array[a],'{}'::uuid[]);
  raise exception using errcode='XX000',message='FAIL: stale ordering accepted';
 exception when serialization_failure then null; end;
 begin
  perform public.move_card(board,a,todo,doing,0,array[a],array[b]);
  raise exception using errcode='XX000',message='FAIL: stale source column accepted';
 exception when serialization_failure then null; end;
 begin
  perform public.move_card(board,a,done_col,done_col,99,array[c,a],array[c,a]);
  raise exception using errcode='XX000',message='FAIL: invalid index accepted';
 exception when invalid_parameter_value then null; end;
 begin
  perform public.move_card(board,a,done_col,current_setting('kanban_test.foreign')::uuid,0,array[c,a],'{}'::uuid[]);
  raise exception 'FAIL: cross-board move accepted';
 exception when insufficient_privilege then null; end;
 if (select array_agg(id order by position) from public.cards where column_id=done_col) is distinct from array[c,a]
 then raise exception 'FAIL: rejected moves changed saved order'; end if;
 if (select count(*) from public.cards)<>3 or exists(select 1 from public.cards where description<>'Preserve metadata'
   or assignee_id<>'00000000-0000-4000-8000-000000000902' or due_date<>'2026-12-17')
 then raise exception 'FAIL: movement lost cards or metadata'; end if;
 begin
  update public.cards set position=99 where id=a;
  raise exception 'FAIL: raw position write allowed';
 exception when insufficient_privilege then null; end;
end $$;
set constraints all immediate;
do $$ begin
 if (select array_agg(position order by position) from public.cards where column_id=current_setting('kanban_test.done')::uuid)
   is distinct from array[0,1] then raise exception 'FAIL: destination position normalization'; end if;
end $$;
-- Owners can move tasks too; this checks a valid same-position request.
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000901',true);
select public.move_card(current_setting('kanban_test.board')::uuid,current_setting('kanban_test.b')::uuid,
 current_setting('kanban_test.doing')::uuid,current_setting('kanban_test.doing')::uuid,0,
 array[current_setting('kanban_test.b')::uuid],array[current_setting('kanban_test.b')::uuid]);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000903',true);
do $$ begin
 begin
  perform public.move_card(current_setting('kanban_test.board')::uuid,current_setting('kanban_test.a')::uuid,
   current_setting('kanban_test.done')::uuid,current_setting('kanban_test.todo')::uuid,0,'{}'::uuid[],'{}'::uuid[]);
  raise exception 'FAIL: outsider moved task';
 exception when insufficient_privilege then null; end;
end $$;
reset role;
set local role anon;
do $$ begin
 begin
  perform public.move_card(current_setting('kanban_test.board')::uuid,current_setting('kanban_test.a')::uuid,
   current_setting('kanban_test.done')::uuid,current_setting('kanban_test.todo')::uuid,0,'{}'::uuid[],'{}'::uuid[]);
  raise exception 'FAIL: anonymous moved task';
 exception when insufficient_privilege then null; end;
end $$;
reset role;
rollback;
select 'PASS: Stage 9 card movement, ordering and stale-state rejection; all fixtures rolled back.' as result;
