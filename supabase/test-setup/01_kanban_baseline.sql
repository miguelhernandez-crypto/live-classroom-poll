-- TEST PROJECT ONLY: classroom-test (cgwzwbcpkzszvgxjsajj).
-- Reproduces Project 1 schema/functions, NOT its production data.
-- Never run against the existing Kanban project. No DROP/TRUNCATE statements.
-- One transaction: any failure rolls back the complete baseline.
begin;
do $$
begin
  if exists (
    select 1 from pg_catalog.pg_class c
    join pg_catalog.pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relkind in ('r', 'p')
  ) or exists (select 1 from auth.users) then
    raise exception 'STOP: baseline requires an empty test project. Existing tables or Auth users found.';
  end if;
  if to_regprocedure('private.sync_auth_profile()') is not null then
    raise exception 'STOP: existing Kanban Auth function found. Do not rerun baseline.';
  end if;
end;
$$;

-- ORIGINAL SOURCE: 202612140001_schema_and_security.sql
-- Stage 4. Run once in this project's Supabase SQL Editor as postgres.
-- The transaction rolls back completely if any statement fails.

create schema if not exists private;
revoke all on schema private from public, anon, authenticated;
grant usage on schema private to authenticated;

create table public.users (
  id uuid primary key references auth.users(id) on delete cascade,
  email text not null check (char_length(btrim(email)) between 3 and 320),
  name text not null check (char_length(btrim(name)) between 1 and 100)
);
create unique index users_email_unique on public.users (lower(btrim(email)));

create table public.boards (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(btrim(name)) between 1 and 100),
  owner_id uuid not null references public.users(id) on delete restrict
);
create index boards_owner_index on public.boards(owner_id);

create table public.board_members (
  board_id uuid not null references public.boards(id) on delete cascade,
  user_id uuid not null references public.users(id) on delete restrict,
  role text not null check (role in ('owner', 'member')),
  primary key (board_id, user_id)
);
create index board_members_user_index on public.board_members(user_id);

create table public.columns (
  id uuid primary key default gen_random_uuid(),
  board_id uuid not null references public.boards(id) on delete cascade,
  title text not null check (char_length(btrim(title)) between 1 and 100),
  position integer not null check (position >= 0),
  constraint columns_board_position_unique unique (board_id, position)
    deferrable initially immediate
);

create table public.cards (
  id uuid primary key default gen_random_uuid(),
  column_id uuid not null references public.columns(id) on delete cascade,
  title text not null check (char_length(btrim(title)) between 1 and 200),
  description text not null check (char_length(btrim(description)) between 1 and 5000),
  assignee_id uuid not null references public.users(id) on delete restrict,
  due_date date not null,
  position integer not null check (position >= 0),
  constraint cards_column_position_unique unique (column_id, position)
    deferrable initially immediate
);
create index cards_assignee_index on public.cards(assignee_id);

-- Profiles mirror provider data, not passwords or board permissions.
create function private.sync_auth_profile()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if new.email is null then
    raise exception 'This application requires an email address';
  end if;
  insert into public.users(id, email, name)
  values (
    new.id,
    lower(btrim(new.email)),
    left(coalesce(nullif(btrim(new.raw_user_meta_data ->> 'name'), ''),
      split_part(new.email, '@', 1)), 100)
  )
  on conflict (id) do update set email = excluded.email, name = excluded.name;
  return new;
end;
$$;

create trigger sync_kanban_auth_profile
after insert or update of email, raw_user_meta_data on auth.users
for each row execute function private.sync_auth_profile();

-- Include accounts created before this migration, if any.
insert into public.users(id, email, name)
select id, lower(btrim(email)),
  left(coalesce(nullif(btrim(raw_user_meta_data ->> 'name'), ''),
    split_part(email, '@', 1)), 100)
from auth.users where email is not null;

-- Small read helpers avoid RLS policies recursively querying themselves.
-- They always derive the current user from auth.uid(), not a submitted user ID.
create function private.can_access_board(target_board uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select auth.uid() is not null and (
    exists (select 1 from public.boards
      where id = target_board and owner_id = auth.uid())
    or exists (select 1 from public.board_members
      where board_id = target_board and user_id = auth.uid())
  );
$$;

create function private.can_read_profile(target_user uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select auth.uid() is not null and (
    target_user = auth.uid()
    or exists (
      select 1 from public.board_members me
      join public.board_members teammate on teammate.board_id = me.board_id
      where me.user_id = auth.uid() and teammate.user_id = target_user
    )
  );
$$;

-- Validate the final transaction state, so creating a board and its owner
-- membership in separate statements of ONE transaction is allowed.
create function private.check_board_memberships()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare
  affected_board uuid;
  board_owner uuid;
begin
  for affected_board in
    select distinct value from unnest(array[
      coalesce((to_jsonb(old) ->> 'board_id')::uuid, (to_jsonb(old) ->> 'id')::uuid),
      coalesce((to_jsonb(new) ->> 'board_id')::uuid, (to_jsonb(new) ->> 'id')::uuid)
    ]) as affected(value) where value is not null
  loop
    select owner_id into board_owner from public.boards where id = affected_board;
    if not found then continue; end if; -- The board may have been deleted.

    if (select count(*) from public.board_members
        where board_id = affected_board and role = 'owner') <> 1
      or not exists (select 1 from public.board_members
        where board_id = affected_board and user_id = board_owner and role = 'owner')
    then
      raise exception 'Board must have exactly one owner membership matching owner_id';
    end if;

    if exists (
      select 1 from public.cards card
      join public.columns col on col.id = card.column_id
      left join public.board_members member
        on member.board_id = col.board_id and member.user_id = card.assignee_id
      where col.board_id = affected_board and member.user_id is null
    ) then
      raise exception 'Reassign tasks before removing their board member';
    end if;
  end loop;
  return null;
end;
$$;

create constraint trigger boards_owner_membership_check
after insert or update or delete on public.boards
deferrable initially deferred for each row
execute function private.check_board_memberships();

create constraint trigger board_members_integrity_check
after insert or update or delete on public.board_members
deferrable initially deferred for each row
execute function private.check_board_memberships();

create function private.check_card_assignee()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare target_board uuid;
begin
  select board_id into target_board from public.columns where id = new.column_id;
  if target_board is null then raise exception 'Column does not exist'; end if;
  -- All later structural write functions use this same board lock.
  perform 1 from public.boards where id = target_board for update;
  if not exists (select 1 from public.board_members
    where board_id = target_board and user_id = new.assignee_id)
  then raise exception 'Assignee must belong to this board'; end if;
  return new;
end;
$$;

create trigger cards_assignee_check
before insert or update of column_id, assignee_id on public.cards
for each row execute function private.check_card_assignee();

-- No user can change the authoritative owner through a future generic update.
create function private.prevent_owner_transfer()
returns trigger language plpgsql set search_path = ''
as $$
begin
  if new.owner_id is distinct from old.owner_id then
    raise exception 'Ownership transfer is not supported';
  end if;
  return new;
end;
$$;
create trigger boards_owner_immutable before update of owner_id on public.boards
for each row execute function private.prevent_owner_transfer();

alter table public.users enable row level security;
alter table public.boards enable row level security;
alter table public.board_members enable row level security;
alter table public.columns enable row level security;
alter table public.cards enable row level security;

revoke all on public.users, public.boards, public.board_members,
  public.columns, public.cards from public, anon, authenticated;
grant select on public.users, public.boards, public.board_members,
  public.columns, public.cards to authenticated;

revoke all on function private.sync_auth_profile() from public, anon, authenticated;
revoke all on function private.check_board_memberships() from public, anon, authenticated;
revoke all on function private.check_card_assignee() from public, anon, authenticated;
revoke all on function private.prevent_owner_transfer() from public, anon, authenticated;
revoke all on function private.can_access_board(uuid) from public, anon, authenticated;
revoke all on function private.can_read_profile(uuid) from public, anon, authenticated;
grant execute on function private.can_access_board(uuid) to authenticated;
grant execute on function private.can_read_profile(uuid) to authenticated;

create policy users_read_shared_profiles on public.users
for select to authenticated using (private.can_read_profile(id));
create policy boards_read_participants on public.boards
for select to authenticated using (private.can_access_board(id));
create policy board_members_read_participants on public.board_members
for select to authenticated using (private.can_access_board(board_id));
create policy columns_read_participants on public.columns
for select to authenticated using (private.can_access_board(board_id));
create policy cards_read_participants on public.cards
for select to authenticated using (exists (
  select 1 from public.columns col
  where col.id = column_id and private.can_access_board(col.board_id)
));

-- Authenticated reads are now protected; direct writes remain denied.
-- Stages 6–10 add individual authorized write RPCs with explicit grants.
notify pgrst, 'reload schema';


-- ORIGINAL SOURCE: 202612150002_board_management.sql
-- Stage 6. Run once AFTER 202612140001_schema_and_security.sql.
-- Adds functions only; preserves the five-table schema and existing data.

create function public.create_board(board_name text)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare new_board uuid;
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  if board_name is null or char_length(btrim(board_name)) not between 1 and 100 then
    raise exception 'Board name must contain 1 to 100 characters' using errcode = '22023';
  end if;
  insert into public.boards(name, owner_id)
  values (btrim(board_name), auth.uid()) returning id into new_board;
  insert into public.board_members(board_id, user_id, role)
  values (new_board, auth.uid(), 'owner');
  insert into public.columns(board_id, title, position) values
    (new_board, 'To Do', 0), (new_board, 'In Progress', 1), (new_board, 'Done', 2);
  return new_board;
end;
$$;

create function public.rename_board(target_board uuid, board_name text)
returns void language plpgsql security definer set search_path = ''
as $$
declare board_owner uuid;
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  select owner_id into board_owner from public.boards where id = target_board for update;
  if not found or board_owner <> auth.uid() then
    raise exception 'Board unavailable or permission denied' using errcode = '42501';
  end if;
  if board_name is null or char_length(btrim(board_name)) not between 1 and 100 then
    raise exception 'Board name must contain 1 to 100 characters' using errcode = '22023';
  end if;
  update public.boards set name = btrim(board_name) where id = target_board;
end;
$$;

create function public.delete_board(target_board uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare board_owner uuid;
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  select owner_id into board_owner from public.boards where id = target_board for update;
  if not found or board_owner <> auth.uid() then
    raise exception 'Board unavailable or permission denied' using errcode = '42501';
  end if;
  delete from public.boards where id = target_board;
end;
$$;

-- Elevated functions authorize explicitly. Raw application writes remain denied.
revoke all on function public.create_board(text) from public, anon, authenticated;
revoke all on function public.rename_board(uuid, text) from public, anon, authenticated;
revoke all on function public.delete_board(uuid) from public, anon, authenticated;
grant execute on function public.create_board(text) to authenticated;
grant execute on function public.rename_board(uuid, text) to authenticated;
grant execute on function public.delete_board(uuid) to authenticated;
notify pgrst, 'reload schema';


-- ORIGINAL SOURCE: 202612150003_column_management.sql
-- Stage 7. Run once after the Stage 4 and Stage 6 migrations.

create function public.add_column(target_board uuid, column_title text)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare board_owner uuid; next_position integer; new_column uuid;
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  -- Serialize additions on this board so simultaneous saves get distinct positions.
  select owner_id into board_owner from public.boards where id = target_board for update;
  if not found or board_owner <> auth.uid() then
    raise exception 'Board unavailable or permission denied' using errcode = '42501';
  end if;
  if column_title is null or char_length(btrim(column_title)) not between 1 and 100 then
    raise exception 'Column title must contain 1 to 100 characters' using errcode = '22023';
  end if;
  select coalesce(max(position), -1) + 1 into next_position
    from public.columns where board_id = target_board;
  insert into public.columns(board_id, title, position)
  values (target_board, btrim(column_title), next_position) returning id into new_column;
  return new_column;
end;
$$;

create function public.rename_column(target_board uuid, target_column uuid, column_title text)
returns void language plpgsql security definer set search_path = ''
as $$
declare board_owner uuid;
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  select owner_id into board_owner from public.boards where id = target_board for update;
  if not found or board_owner <> auth.uid() then
    raise exception 'Board unavailable or permission denied' using errcode = '42501';
  end if;
  if column_title is null or char_length(btrim(column_title)) not between 1 and 100 then
    raise exception 'Column title must contain 1 to 100 characters' using errcode = '22023';
  end if;
  update public.columns set title = btrim(column_title)
  where id = target_column and board_id = target_board;
  if not found then
    raise exception 'Column unavailable or permission denied' using errcode = '42501';
  end if;
end;
$$;

revoke all on function public.add_column(uuid, text) from public, anon, authenticated;
revoke all on function public.rename_column(uuid, uuid, text) from public, anon, authenticated;
grant execute on function public.add_column(uuid, text) to authenticated;
grant execute on function public.rename_column(uuid, uuid, text) to authenticated;
notify pgrst, 'reload schema';


-- ORIGINAL SOURCE: 202612150004_card_management.sql
-- Stage 8. Run once after the Stage 4, 6 and 7 migrations.

create function public.create_card(target_board uuid, target_column uuid,
  card_title text, card_description text, card_assignee uuid, card_due_date date)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare new_card uuid; next_position integer;
begin
  if auth.uid() is null then raise exception 'Authentication required' using errcode = '42501'; end if;
  perform 1 from public.boards where id = target_board for update;
  if not found or not private.can_access_board(target_board) then
    raise exception 'Board unavailable or permission denied' using errcode = '42501';
  end if;
  if not exists (select 1 from public.columns where id = target_column and board_id = target_board) then
    raise exception 'Column unavailable or permission denied' using errcode = '42501';
  end if;
  if card_title is null or char_length(btrim(card_title)) not between 1 and 200
    or card_description is null or char_length(btrim(card_description)) not between 1 and 5000
    or card_assignee is null or card_due_date is null
  then raise exception 'All card fields are required and must meet length limits' using errcode = '22023'; end if;
  select coalesce(max(position), -1) + 1 into next_position
    from public.cards where column_id = target_column;
  insert into public.cards(column_id, title, description, assignee_id, due_date, position)
  values (target_column, btrim(card_title), btrim(card_description), card_assignee, card_due_date, next_position)
  returning id into new_card;
  -- The Stage 4 trigger enforces same-board assignment as well.
  return new_card;
end;
$$;

create function public.update_card(target_board uuid, target_card uuid,
  card_title text, card_description text, card_assignee uuid, card_due_date date)
returns void language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is null then raise exception 'Authentication required' using errcode = '42501'; end if;
  perform 1 from public.boards where id = target_board for update;
  if not found or not private.can_access_board(target_board) then
    raise exception 'Board unavailable or permission denied' using errcode = '42501';
  end if;
  if not exists (select 1 from public.cards card join public.columns col on col.id = card.column_id
    where card.id = target_card and col.board_id = target_board)
  then raise exception 'Card unavailable or permission denied' using errcode = '42501'; end if;
  if card_title is null or char_length(btrim(card_title)) not between 1 and 200
    or card_description is null or char_length(btrim(card_description)) not between 1 and 5000
    or card_assignee is null or card_due_date is null
  then raise exception 'All card fields are required and must meet length limits' using errcode = '22023'; end if;
  update public.cards set title = btrim(card_title), description = btrim(card_description),
    assignee_id = card_assignee, due_date = card_due_date where id = target_card;
  -- Metadata edits do not change a card's column or position.
end;
$$;

create function public.delete_card(target_board uuid, target_card uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare source_column uuid;
begin
  if auth.uid() is null then raise exception 'Authentication required' using errcode = '42501'; end if;
  perform 1 from public.boards where id = target_board for update;
  if not found or not private.can_access_board(target_board) then
    raise exception 'Board unavailable or permission denied' using errcode = '42501';
  end if;
  select card.column_id into source_column from public.cards card
    join public.columns col on col.id = card.column_id
    where card.id = target_card and col.board_id = target_board;
  if not found then raise exception 'Card unavailable or permission denied' using errcode = '42501'; end if;
  delete from public.cards where id = target_card;
  set constraints public.cards_column_position_unique deferred;
  with ordered as (
    select id, (row_number() over (order by position, id) - 1)::integer as new_position
    from public.cards where column_id = source_column
  )
  update public.cards set position = ordered.new_position from ordered where public.cards.id = ordered.id;
end;
$$;

revoke all on function public.create_card(uuid,uuid,text,text,uuid,date) from public, anon, authenticated;
revoke all on function public.update_card(uuid,uuid,text,text,uuid,date) from public, anon, authenticated;
revoke all on function public.delete_card(uuid,uuid) from public, anon, authenticated;
grant execute on function public.create_card(uuid,uuid,text,text,uuid,date) to authenticated;
grant execute on function public.update_card(uuid,uuid,text,text,uuid,date) to authenticated;
grant execute on function public.delete_card(uuid,uuid) to authenticated;
notify pgrst, 'reload schema';


-- ORIGINAL SOURCE: 202612150005_card_movement.sql
-- Stage 9. Run once after the earlier migrations.

create function public.move_card(target_board uuid, target_card uuid, source_column uuid,
  target_column uuid, target_index integer, expected_source uuid[], expected_destination uuid[])
returns void language plpgsql security definer set search_path = ''
as $$
declare
  actual_source_column uuid;
  actual_source uuid[];
  actual_destination uuid[];
  source_after uuid[];
  destination_base uuid[];
  destination_after uuid[];
begin
  if auth.uid() is null then raise exception 'Authentication required' using errcode = '42501'; end if;
  -- Card creation/deletion and all moves use the same per-board lock.
  perform 1 from public.boards where id = target_board for update;
  if not found or not private.can_access_board(target_board) then
    raise exception 'Board unavailable or permission denied' using errcode = '42501';
  end if;
  select card.column_id into actual_source_column from public.cards card
    join public.columns col on col.id = card.column_id
    where card.id = target_card and col.board_id = target_board;
  if not found or not exists(select 1 from public.columns where id=target_column and board_id=target_board) then
    raise exception 'Card or column unavailable' using errcode = '42501';
  end if;
  if actual_source_column is distinct from source_column then
    raise exception 'Board order changed; refresh and retry' using errcode = '40001';
  end if;
  select coalesce(array_agg(id order by position,id), '{}'::uuid[]) into actual_source
    from public.cards where column_id=source_column;
  select coalesce(array_agg(id order by position,id), '{}'::uuid[]) into actual_destination
    from public.cards where column_id=target_column;
  if expected_source is distinct from actual_source or expected_destination is distinct from actual_destination then
    raise exception 'Board order changed; refresh and retry' using errcode = '40001';
  end if;
  source_after := array_remove(actual_source,target_card);
  destination_base := array_remove(actual_destination,target_card);
  if target_index is null or target_index < 0 or target_index > cardinality(destination_base) then
    raise exception 'Invalid destination position' using errcode = '22023';
  end if;
  destination_after := coalesce(destination_base[1:target_index], '{}'::uuid[])
    || array[target_card]
    || coalesce(destination_base[target_index+1:cardinality(destination_base)], '{}'::uuid[]);
  set constraints public.cards_column_position_unique deferred;
  update public.cards set column_id=target_column where id=target_card;
  if source_column <> target_column then
    update public.cards set position=ordered.ordinal::integer-1
    from unnest(source_after) with ordinality as ordered(id,ordinal)
    where public.cards.id=ordered.id;
  end if;
  update public.cards set position=ordered.ordinal::integer-1
    from unnest(destination_after) with ordinality as ordered(id,ordinal)
    where public.cards.id=ordered.id;
end;
$$;
revoke all on function public.move_card(uuid,uuid,uuid,uuid,integer,uuid[],uuid[]) from public,anon,authenticated;
grant execute on function public.move_card(uuid,uuid,uuid,uuid,integer,uuid[],uuid[]) to authenticated;
notify pgrst, 'reload schema';


-- ORIGINAL SOURCE: 202612150006_board_members.sql
-- Stage 10. Run once after the earlier migrations. No email or new tables.

create function public.invite_board_member(target_board uuid, member_email text)
returns text language plpgsql security definer set search_path = ''
as $$
declare board_owner uuid; teammate uuid; normalized_email text;
begin
  if auth.uid() is null then raise exception 'Authentication required' using errcode='42501'; end if;
  select owner_id into board_owner from public.boards where id=target_board for update;
  if not found or board_owner<>auth.uid() then
    raise exception 'Board unavailable or permission denied' using errcode='42501';
  end if;
  normalized_email:=lower(btrim(member_email));
  if normalized_email is null or char_length(normalized_email) not between 3 and 320
    or normalized_email !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$'
  then raise exception 'A valid email is required' using errcode='22023'; end if;
  -- Exact lookup happens only after ownership has been verified.
  select id into teammate from public.users where lower(btrim(email))=normalized_email;
  if not found then return 'registration_required'; end if;
  insert into public.board_members(board_id,user_id,role) values(target_board,teammate,'member')
  on conflict(board_id,user_id) do nothing;
  if found then return 'added'; end if;
  return 'already_member';
end;
$$;

create function public.remove_board_member(target_board uuid, target_user uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare board_owner uuid;
begin
  if auth.uid() is null then raise exception 'Authentication required' using errcode='42501'; end if;
  select owner_id into board_owner from public.boards where id=target_board for update;
  if not found or board_owner<>auth.uid() then
    raise exception 'Board unavailable or permission denied' using errcode='42501';
  end if;
  if target_user=board_owner then
    raise exception 'The owner cannot be removed' using errcode='22023';
  end if;
  if not exists(select 1 from public.board_members where board_id=target_board and user_id=target_user) then
    raise exception 'Member unavailable or permission denied' using errcode='42501';
  end if;
  -- Reassignment and removal share a transaction and the board's mutation lock.
  update public.cards set assignee_id=board_owner
  where assignee_id=target_user and column_id in (select id from public.columns where board_id=target_board);
  delete from public.board_members where board_id=target_board and user_id=target_user;
end;
$$;

revoke all on function public.invite_board_member(uuid,text) from public,anon,authenticated;
revoke all on function public.remove_board_member(uuid,uuid) from public,anon,authenticated;
grant execute on function public.invite_board_member(uuid,text) to authenticated;
grant execute on function public.remove_board_member(uuid,uuid) to authenticated;
notify pgrst, 'reload schema';

commit;
select 'PASS: empty test project baseline installed; no production data copied.' as result;
