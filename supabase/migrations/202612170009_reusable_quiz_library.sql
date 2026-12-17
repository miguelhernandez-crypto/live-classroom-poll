-- Editable reusable quiz library; immutable historical revisions stay hidden.
begin;
alter table public.classroom_quizzes
 add column library_id uuid,
 add column archived boolean not null default false;
update public.classroom_quizzes set library_id = id;
alter table public.classroom_quizzes alter column library_id set not null;
alter table public.classroom_quizzes add constraint classroom_quiz_library_root
 foreign key (library_id) references public.classroom_quizzes(id) on delete restrict;
create unique index classroom_quiz_current_library on public.classroom_quizzes(library_id) where not archived;
create function private.classroom_assign_library()
returns trigger language plpgsql set search_path = ''
as $$ begin
 if new.library_id is null then new.library_id := new.id; end if;
 return new;
end; $$;
revoke all on function private.classroom_assign_library() from public, anon, authenticated;
create trigger classroom_assign_library before insert on public.classroom_quizzes
 for each row execute function private.classroom_assign_library();

create or replace function public.classroom_save_quiz(
  quiz_payload jsonb, target_quiz uuid default null, expected_version integer default null
)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  saved_id uuid;
  family_id uuid;
  saved_version integer;
  quiz_row public.classroom_quizzes%rowtype;
  question_data jsonb;
  choice_data jsonb;
  question_position integer;
  choice_position integer;
  saved_question_id uuid;
begin
  if not exists (select 1 from auth.users u join public.users p on p.id = u.id
    where u.id = auth.uid() and u.is_anonymous is false and u.email is not null) then
    raise exception 'A registered host account is required' using errcode = '42501';
  end if;
  if quiz_payload is null or jsonb_typeof(quiz_payload) is distinct from 'object' then
    raise exception 'Invalid quiz data' using errcode = '22023';
  end if;
  if jsonb_typeof(quiz_payload -> 'title') is distinct from 'string'
    or char_length(btrim(quiz_payload ->> 'title')) not between 1 and 100 then
    raise exception 'Quiz title must contain 1 to 100 characters' using errcode = '22023';
  end if;
  if jsonb_typeof(quiz_payload -> 'questions') is distinct from 'array' then
    raise exception 'Questions must be an array' using errcode = '22023';
  end if;
  if jsonb_array_length(quiz_payload -> 'questions') > 50 then
    raise exception 'A quiz supports at most 50 questions' using errcode = '22023';
  end if;
  -- Incomplete drafts are valid: zero questions/choices are allowed until hosting.
  for question_data in select value from jsonb_array_elements(quiz_payload -> 'questions') loop
    if jsonb_typeof(question_data) is distinct from 'object'
      or jsonb_typeof(question_data -> 'prompt') is distinct from 'string'
      or char_length(btrim(question_data ->> 'prompt')) not between 1 and 1000 then
      raise exception 'Each question needs a prompt of 1 to 1000 characters' using errcode = '22023';
    end if;
    if jsonb_typeof(question_data -> 'choices') is distinct from 'array' then
      raise exception 'Choices must be an array' using errcode = '22023';
    end if;
    if jsonb_array_length(question_data -> 'choices') > 6 then
      raise exception 'A question supports at most 6 choices' using errcode = '22023';
    end if;
    if question_data ? 'correctIndex' and question_data->'correctIndex' <> 'null'::jsonb then
      if jsonb_typeof(question_data->'correctIndex') is distinct from 'number'
        or (question_data->>'correctIndex') !~ '^[0-5]$' then
        raise exception 'Select one valid correct answer' using errcode = '22023';
      end if;
      if (question_data->>'correctIndex')::integer >= jsonb_array_length(question_data->'choices') then
        raise exception 'Correct answer must be one of the choices' using errcode = '22023';
      end if;
    end if;
    for choice_data in select value from jsonb_array_elements(question_data -> 'choices') loop
      if jsonb_typeof(choice_data) is distinct from 'string'
        or char_length(btrim(choice_data #>> '{}')) not between 1 and 300 then
        raise exception 'Each choice needs text of 1 to 300 characters' using errcode = '22023';
      end if;
    end loop;
  end loop;

  if target_quiz is null then
    if expected_version is not null then
      raise exception 'New quiz cannot have an expected version' using errcode = '22023';
    end if;
    insert into public.classroom_quizzes(owner_id, title)
    values (auth.uid(), btrim(quiz_payload ->> 'title'))
    returning id, version into saved_id, saved_version;
  else
    select q.library_id into family_id from public.classroom_quizzes q
      where q.id = target_quiz and q.owner_id = auth.uid();
    if not found then raise exception 'Quiz unavailable or permission denied' using errcode = '42501'; end if;
    -- Every save/create for the library acquires the stable root, then current revision.
    perform 1 from public.classroom_quizzes where id = family_id for update;
    select * into quiz_row from public.classroom_quizzes
      where library_id = family_id and not archived for update;
    if not found or quiz_row.owner_id <> auth.uid() then
      raise exception 'Quiz unavailable or permission denied' using errcode = '42501';
    end if;
    if quiz_row.id <> target_quiz or expected_version is null or expected_version <> quiz_row.version then
      raise exception 'Quiz changed since you opened it' using errcode = '40001';
    end if;
    if quiz_row.locked_at is not null or exists (select 1 from public.classroom_sessions where quiz_id = quiz_row.id) then
      -- Keep all prior sessions/questions/choices/answer keys intact. Only the newest
      -- revision appears in the library; the user keeps the same editor URL/title.
      update public.classroom_quizzes set archived = true where id = quiz_row.id;
      insert into public.classroom_quizzes(owner_id, title, version, library_id)
      values (auth.uid(), btrim(quiz_payload->>'title'), quiz_row.version + 1, family_id)
      returning id, version into saved_id, saved_version;
    else
      update public.classroom_quizzes set title = btrim(quiz_payload->>'title'),
        version = version + 1, updated_at = clock_timestamp()
      where id = quiz_row.id returning id, version into saved_id, saved_version;
      delete from public.classroom_questions where quiz_id = saved_id;
    end if;
  end if;

  for question_data, question_position in
    select value, (ordinality - 1)::integer
    from jsonb_array_elements(quiz_payload -> 'questions') with ordinality
  loop
    insert into public.classroom_questions(quiz_id, prompt, position)
    values (saved_id, btrim(question_data ->> 'prompt'), question_position)
    returning id into saved_question_id;
    for choice_data, choice_position in
      select value, (ordinality - 1)::integer
      from jsonb_array_elements(question_data -> 'choices') with ordinality
    loop
      insert into public.classroom_answer_choices(question_id, label, position)
      values (saved_question_id, btrim(choice_data #>> '{}'), choice_position);
    end loop;
    if question_data ? 'correctIndex' and question_data->'correctIndex' <> 'null'::jsonb then
      insert into private.classroom_answer_keys(question_id, choice_id)
      select saved_question_id, c.id from public.classroom_answer_choices c
      where c.question_id = saved_question_id and c.position = (question_data->>'correctIndex')::integer;
    end if;
  end loop;
  return jsonb_build_object('id', saved_id, 'version', saved_version, 'library_id', coalesce(family_id, saved_id));
end;
$$;
create or replace function public.classroom_create_session(target_quiz uuid, session_code text, expected_quiz_version integer)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  quiz_row public.classroom_quizzes%rowtype;
  session_id uuid;
  family_id uuid;
begin
  if not private.classroom_owns_quiz(target_quiz) then
    raise exception 'Quiz unavailable or permission denied' using errcode = '42501';
  end if;
  select library_id into family_id from public.classroom_quizzes where id = target_quiz;
  perform 1 from public.classroom_quizzes where id = family_id for update;
  select * into quiz_row from public.classroom_quizzes where library_id = family_id and not archived for update;
  if not found or quiz_row.id <> target_quiz or expected_quiz_version is null or quiz_row.version <> expected_quiz_version then
    raise exception 'Quiz changed; reopen the saved quiz' using errcode = '40001';
  end if;
  select s.id into session_id from public.classroom_sessions s
    join public.classroom_quizzes q on q.id = s.quiz_id
    where q.library_id = family_id and s.status in ('lobby', 'live');
  if found then return session_id; end if;
  if session_code is null or session_code !~ '^[A-HJ-NP-Z2-9]{6}$' then
    raise exception 'Invalid six-character join code' using errcode = '22023';
  end if;
  if not exists (select 1 from public.classroom_questions where quiz_id = target_quiz)
    or (select count(*) from public.classroom_questions where quiz_id = target_quiz) > 50
    or exists (
      select 1 from public.classroom_questions q
      left join public.classroom_answer_choices c on c.question_id = q.id
      where q.quiz_id = target_quiz group by q.id having count(c.id) not between 2 and 6
    ) then
    raise exception 'Hosting requires questions with two to six choices each' using errcode = '22023';
  end if;
  if exists (select 1 from public.classroom_questions q
    where q.quiz_id = target_quiz and not exists (select 1 from private.classroom_answer_keys k where k.question_id = q.id)) then
    raise exception 'Select one correct answer for every question before hosting' using errcode = '22023';
  end if;
  insert into public.classroom_sessions(quiz_id, join_code, timed, scoring_mode)
  values (target_quiz, session_code, true, 'speed') returning id into session_id;
  update public.classroom_quizzes set locked_at = coalesce(locked_at, clock_timestamp()), updated_at = clock_timestamp()
  where id = target_quiz;
  return session_id;
end;
$$;
notify pgrst, 'reload schema';
commit;
select 'PASS: one editable library quiz with preserved session history installed.' as result;
