-- Classroom-only live snapshot and voting. Test in isolation first.
begin;
create function public.classroom_student_snapshot(target_session uuid)
returns jsonb language sql stable security definer set search_path = ''
as $$
 select jsonb_build_object(
   'session', to_jsonb(s), 'participant', to_jsonb(p),
   'question', case when s.status = 'live' then to_jsonb(q) else null end,
   'choices', case when s.status = 'live' then coalesce((select jsonb_agg(to_jsonb(c) order by c.position)
       from public.classroom_answer_choices c where c.question_id = q.id), '[]'::jsonb) else '[]'::jsonb end,
   'response', case when s.status = 'live' then (select to_jsonb(r) from public.classroom_responses r
       where r.participant_id = p.id and r.question_id = s.current_question_id) else null end
 )
 from public.classroom_sessions s
 join public.classroom_participants p on p.session_id = s.id and p.auth_user_id = auth.uid()
 join auth.users u on u.id = p.auth_user_id and u.is_anonymous is true
 left join public.classroom_questions q on q.id = s.current_question_id and q.quiz_id = s.quiz_id
 where s.id = target_session;
$$;

create function public.classroom_submit_vote(target_session uuid, target_question uuid, selected_choice uuid)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
 caller uuid := auth.uid();
 s public.classroom_sessions%rowtype;
 participant uuid;
 existing public.classroom_responses%rowtype;
 response_id uuid;
begin
 if caller is null or not exists (select 1 from auth.users where id = caller and is_anonymous is true) then
   raise exception using errcode = '42501', message = 'Student identity required.';
 end if;
 -- The same row lock is used by start/next/end/admission.
 select * into s from public.classroom_sessions where id = target_session for update;
 if not found then raise exception using errcode = '42501', message = 'Session unavailable.'; end if;
 select id into participant from public.classroom_participants where session_id = s.id and auth_user_id = caller;
 if participant is null then raise exception using errcode = '42501', message = 'Join this session first.'; end if;
 select * into existing from public.classroom_responses where participant_id = participant and question_id = target_question;
 if found then
   if existing.choice_id = selected_choice then return existing.id; end if;
   raise exception using errcode = '55000', message = 'Your answer is already saved and cannot be changed.';
 end if;
 if s.status <> 'live' or s.current_question_id is distinct from target_question then
   raise exception using errcode = '55000', message = 'This question is no longer accepting answers.';
 end if;
 if not exists (select 1 from public.classroom_answer_choices where id = selected_choice and question_id = target_question) then
   raise exception using errcode = '22023', message = 'Choose an answer to the current question.';
 end if;
 insert into public.classroom_responses(session_id, quiz_id, participant_id, question_id, choice_id)
 values (s.id, s.quiz_id, participant, target_question, selected_choice) returning id into response_id;
 return response_id;
end;
$$;
revoke all on function public.classroom_student_snapshot(uuid) from public, anon, authenticated;
revoke all on function public.classroom_submit_vote(uuid, uuid, uuid) from public, anon, authenticated;
grant execute on function public.classroom_student_snapshot(uuid) to authenticated;
grant execute on function public.classroom_submit_vote(uuid, uuid, uuid) to authenticated;
-- Add only required classroom tables. Preserve existing publication membership.
do $$ declare target text; begin
 if not exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
   create publication supabase_realtime;
 end if;
 foreach target in array array['classroom_sessions','classroom_participants','classroom_responses'] loop
   if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = target) then
     execute format('alter publication supabase_realtime add table public.%I', target);
   end if;
 end loop;
end $$;
notify pgrst, 'reload schema';
commit;
select 'PASS: student snapshots, voting and classroom realtime installed.' as result;
