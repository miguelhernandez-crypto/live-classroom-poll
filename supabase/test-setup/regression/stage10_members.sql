-- TEST PROJECT ONLY: classroom-test. Original Project 1 regression; synthetic fixtures roll back.
-- Run this ENTIRE file in SQL Editor after the Stage 10 migration.
-- Simulated authenticated roles test database permissions; real browser tests follow.
begin;
insert into auth.users(id,email,raw_user_meta_data) values
 ('00000000-0000-4000-8000-000000001001','invite-owner@example.invalid','{"name":"Invite Owner"}'),
 ('00000000-0000-4000-8000-000000001002','invite-member@example.invalid','{"name":"Invite Member"}'),
 ('00000000-0000-4000-8000-000000001003','invite-outsider@example.invalid','{"name":"Invite Outsider"}');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001001',true);
select set_config('kanban_test.board',public.create_board('Invitation test')::text,true);
select set_config('kanban_test.other',public.create_board('Other invitation test')::text,true);
do $$
declare b uuid:=current_setting('kanban_test.board')::uuid;
begin
 if public.invite_board_member(b,' INVITE-MEMBER@example.invalid ') <> 'added'
 then raise exception 'FAIL: normalized invitation'; end if;
 if public.invite_board_member(b,'invite-member@example.invalid') <> 'already_member'
 then raise exception 'FAIL: duplicate invitation'; end if;
 if public.invite_board_member(b,'invite-owner@example.invalid') <> 'already_member'
 then raise exception 'FAIL: owner self invitation'; end if;
 if public.invite_board_member(b,'missing@example.invalid') <> 'registration_required'
 then raise exception 'FAIL: unknown email'; end if;
 if (select count(*) from public.board_members where board_id=b) <> 2
 or not exists(select 1 from public.board_members where board_id=b and user_id=auth.uid() and role='owner')
 then raise exception 'FAIL: membership integrity'; end if;
 begin
  perform public.invite_board_member(b,'invalid');
  raise exception 'FAIL: invalid email accepted';
 exception when invalid_parameter_value then null; end;
 begin
  perform public.remove_board_member(b,auth.uid());
  raise exception 'FAIL: owner removal';
 exception when invalid_parameter_value then null; end;
 perform public.invite_board_member(current_setting('kanban_test.other')::uuid,'invite-member@example.invalid');
end $$;
select set_config('kanban_test.column',id::text,true) from public.columns
 where board_id=current_setting('kanban_test.board')::uuid and position=0;
select set_config('kanban_test.other_column',id::text,true) from public.columns
 where board_id=current_setting('kanban_test.other')::uuid and position=0;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001002',true);
do $$
declare b uuid:=current_setting('kanban_test.board')::uuid;
begin
 if not exists(select 1 from public.boards where id=b)
 or (select count(*) from public.columns where board_id=b)<>3
 or not exists(select 1 from public.users where id='00000000-0000-4000-8000-000000001001')
 then raise exception 'FAIL: invited member reads'; end if;
 begin
  perform public.invite_board_member(b,'invite-outsider@example.invalid');
  raise exception 'FAIL: member invitation';
 exception when insufficient_privilege then null; end;
 begin
  perform public.remove_board_member(b,auth.uid());
  raise exception 'FAIL: member removal';
 exception when insufficient_privilege then null; end;
end $$;
select set_config('kanban_test.card',public.create_card(current_setting('kanban_test.board')::uuid,
 current_setting('kanban_test.column')::uuid,'Shared task','Description',auth.uid(),'2026-12-17')::text,true);
select set_config('kanban_test.other_card',public.create_card(current_setting('kanban_test.other')::uuid,
 current_setting('kanban_test.other_column')::uuid,'Other shared task','Description',auth.uid(),'2026-12-17')::text,true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001003',true);
do $$ begin
 if exists(select 1 from public.boards where id=current_setting('kanban_test.board')::uuid)
 then raise exception 'FAIL: outsider reads board'; end if;
 begin
  perform public.invite_board_member(current_setting('kanban_test.board')::uuid,'invite-outsider@example.invalid');
  raise exception 'FAIL: outsider self addition';
 exception when insufficient_privilege then null; end;
 begin
  perform public.remove_board_member(current_setting('kanban_test.board')::uuid,'00000000-0000-4000-8000-000000001002');
  raise exception 'FAIL: outsider removal';
 exception when insufficient_privilege then null; end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001001',true);
select public.remove_board_member(current_setting('kanban_test.board')::uuid,'00000000-0000-4000-8000-000000001002');
set constraints all immediate;
do $$ begin
 if not exists(select 1 from public.cards where id=current_setting('kanban_test.card')::uuid and assignee_id=auth.uid())
 or not exists(select 1 from public.cards where id=current_setting('kanban_test.other_card')::uuid and assignee_id='00000000-0000-4000-8000-000000001002')
 then raise exception 'FAIL: board-scoped reassignment'; end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001002',true);
do $$ begin
 if exists(select 1 from public.boards where id=current_setting('kanban_test.board')::uuid)
 or exists(select 1 from public.columns where board_id=current_setting('kanban_test.board')::uuid)
 or exists(select 1 from public.cards where id=current_setting('kanban_test.card')::uuid)
 then raise exception 'FAIL: removed member reads'; end if;
 begin
  perform public.delete_card(current_setting('kanban_test.board')::uuid,current_setting('kanban_test.card')::uuid);
  raise exception 'FAIL: removed member writes';
 exception when insufficient_privilege then null; end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001001',true);
do $$ begin
 if public.invite_board_member(current_setting('kanban_test.board')::uuid,'invite-member@example.invalid') <> 'added'
 then raise exception 'FAIL: reinvitation'; end if;
end $$;
reset role;
set local role anon;
do $$ begin
 begin
  perform public.invite_board_member(current_setting('kanban_test.board')::uuid,'invite-member@example.invalid');
  raise exception 'FAIL: anonymous invitation';
 exception when insufficient_privilege then null; end;
 begin
  perform public.remove_board_member(current_setting('kanban_test.board')::uuid,'00000000-0000-4000-8000-000000001002');
  raise exception 'FAIL: anonymous removal';
 exception when insufficient_privilege then null; end;
end $$;
reset role;
rollback;
select 'PASS: Stage 10 invitations, removal, reassignment and permissions; all fixtures rolled back.' as result;
