-- Read-only host snapshot extension. No game rules, student data or permissions change.
begin;
create or replace function public.classroom_host_round(target_session uuid)
returns jsonb language sql stable security definer set search_path = ''
as $$
 select jsonb_build_object('session', to_jsonb(s), 'server_now', clock_timestamp(),
   'round_closed', not s.timed or (s.question_deadline is not null and clock_timestamp() >= coalesce(s.question_closed_at, s.question_deadline)),
   'close_reason', case when s.question_closed_at is not null then 'all_answered'
      when s.timed and clock_timestamp() >= s.question_deadline then 'time_up' else null end,
   'correct_label', case when s.timed and clock_timestamp() >= coalesce(s.question_closed_at, s.question_deadline) then c.label else null end,
   'answer_counts', (select coalesce(jsonb_agg(to_jsonb(tally) order by tally.position), '[]'::jsonb)
      from (select choice.id as choice_id, choice.label, choice.position, count(response.id)::integer as count
        from public.classroom_answer_choices choice
        left join public.classroom_responses response on response.choice_id = choice.id and response.session_id = s.id
        where choice.question_id = s.current_question_id
        group by choice.id, choice.label, choice.position) tally),
   'participant_count', (select count(*) from public.classroom_participants p where p.session_id = s.id),
   'answer_count', (select count(*) from public.classroom_responses r where r.session_id = s.id and r.question_id = s.current_question_id),
   'leaderboard', case when s.status = 'ended' or (s.timed and clock_timestamp() >= coalesce(s.question_closed_at, s.question_deadline))
      then private.classroom_rankings(s.id, clock_timestamp()) else '[]'::jsonb end)
 from public.classroom_sessions s
 left join private.classroom_answer_keys k on k.question_id = s.current_question_id
 left join public.classroom_answer_choices c on c.id = k.choice_id
 where s.id = target_session and private.classroom_owns_session(s.id);
$$;
notify pgrst, 'reload schema';
commit;
select 'PASS: host answer-count snapshot installed.' as result;
