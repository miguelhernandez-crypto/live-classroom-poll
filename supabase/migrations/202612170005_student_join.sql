-- Classroom-only admission; install in classroom-test first.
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
notify pgrst, 'reload schema';
commit;
select 'PASS: student admission installed.' as result;
