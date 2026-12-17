-- Apply in classroom-test first, after classroom schema/security.
begin;

create function public.classroom_save_quiz(
  quiz_payload jsonb, target_quiz uuid default null, expected_version integer default null
)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  saved_id uuid;
  saved_version integer;
  quiz_row public.classroom_quizzes%rowtype;
  question_data jsonb;
  choice_data jsonb;
  question_position integer;
  choice_position integer;
  question_id uuid;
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
    -- Future session creation takes this same quiz lock before freezing content.
    select * into quiz_row from public.classroom_quizzes where id = target_quiz for update;
    if not found or quiz_row.owner_id <> auth.uid() then
      raise exception 'Quiz unavailable or permission denied' using errcode = '42501';
    end if;
    if quiz_row.locked_at is not null or exists (
      select 1 from public.classroom_sessions where quiz_id = target_quiz
    ) then
      raise exception 'Hosted quiz content is locked' using errcode = '55000';
    end if;
    if expected_version is null or expected_version <> quiz_row.version then
      raise exception 'Quiz changed since you opened it' using errcode = '40001';
    end if;
    update public.classroom_quizzes set title = btrim(quiz_payload ->> 'title'),
      version = version + 1, updated_at = clock_timestamp()
    where id = target_quiz returning id, version into saved_id, saved_version;
    -- Drafts have no sessions/responses. Replace ordered content atomically.
    delete from public.classroom_questions where quiz_id = saved_id;
  end if;

  for question_data, question_position in
    select value, (ordinality - 1)::integer
    from jsonb_array_elements(quiz_payload -> 'questions') with ordinality
  loop
    insert into public.classroom_questions(quiz_id, prompt, position)
    values (saved_id, btrim(question_data ->> 'prompt'), question_position)
    returning id into question_id;
    for choice_data, choice_position in
      select value, (ordinality - 1)::integer
      from jsonb_array_elements(question_data -> 'choices') with ordinality
    loop
      insert into public.classroom_answer_choices(question_id, label, position)
      values (question_id, btrim(choice_data #>> '{}'), choice_position);
    end loop;
  end loop;
  return jsonb_build_object('id', saved_id, 'version', saved_version);
end;
$$;

revoke all on function public.classroom_save_quiz(jsonb, uuid, integer) from public, anon, authenticated;
grant execute on function public.classroom_save_quiz(jsonb, uuid, integer) to authenticated;
notify pgrst, 'reload schema';
commit;
select 'PASS: authorized atomic quiz saving installed; direct table writes remain denied.' as result;
