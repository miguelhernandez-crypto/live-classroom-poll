-- First validate in classroom-test; shared production application is NOT authorized here.
-- Requires Project 1 schema. Preserves tables, records, policies, and permanent profiles.
begin;

do $$
begin
  if to_regprocedure('private.sync_auth_profile()') is null
    or to_regclass('public.users') is null then
    raise exception 'Missing Kanban prerequisites. Install the test baseline first.';
  end if;
  if not exists (
    select 1 from pg_catalog.pg_trigger
    where tgrelid = 'auth.users'::regclass
      and tgname = 'sync_kanban_auth_profile'
      and tgfoid = 'private.sync_auth_profile()'::regprocedure
      and not tgisinternal
  ) then
    raise exception 'Unexpected Auth trigger configuration. Stop and review before proceeding.';
  end if;
end;
$$;

-- The only behavior change: provider-marked anonymous identities do not get
-- Kanban profiles. raw_user_meta_data cannot grant this exception.
create or replace function private.sync_auth_profile()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if new.is_anonymous is true then
    return new;
  end if;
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

revoke all on function private.sync_auth_profile() from public, anon, authenticated;
commit;
select 'PASS: anonymous Auth compatibility installed; existing email behavior preserved.' as result;
