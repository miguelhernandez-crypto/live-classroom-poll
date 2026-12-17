import { createClient } from "@/lib/supabase/server";
import { requireHost } from "@/lib/supabase/require-host";
import { loadHostSession } from "./queries";
import { collectHistoryRows, summarizeHistory } from "./history-data";

const PAGE_SIZE = 25;
export async function listSessionHistory(page: number) {
  const host = await requireHost();
  const client = await createClient();
  const result = await client.from("classroom_sessions")
    .select("*,quiz:classroom_quizzes!inner(title,library_id,owner_id)")
    .eq("status", "ended").eq("quiz.owner_id", host.id)
    .order("created_at", { ascending: false }).order("id", { ascending: false })
    .range((page - 1) * PAGE_SIZE, page * PAGE_SIZE);
  if (result.error) throw new Error("Unable to load session history.");
  return { sessions: result.data.slice(0, PAGE_SIZE), hasMore: result.data.length > PAGE_SIZE };
}

export async function loadSessionHistory(sessionId: string) {
  await requireHost();
  const source = await loadHostSession(sessionId);
  if (!source) return null;
  if (source.session.status !== "ended") return { ongoing: true as const, session: source.session };
  const client = await createClient();
  const [participants, responses, final, answerKey] = await Promise.all([
    collectHistoryRows((from, to) => client.from("classroom_participants").select("id,session_id,nickname,joined_at")
      .eq("session_id", source.session.id).order("joined_at").order("id").range(from, to)),
    collectHistoryRows((from, to) => client.from("classroom_responses").select("id,session_id,participant_id,question_id,choice_id,submitted_at")
      .eq("session_id", source.session.id).order("id").range(from, to)),
    client.rpc("classroom_host_round", { target_session: source.session.id }),
    client.rpc("classroom_quiz_answer_key", { target_quiz: source.quiz.id }),
  ]);
  if (final.error || !final.data || answerKey.error) throw new Error("Unable to load saved results.");
  return { ...source, ongoing: false as const, participants, responseCount: responses.length,
    leaderboard: final.data.leaderboard,
    summaries: summarizeHistory(source.session, source.questions, source.choices, participants, responses, answerKey.data) };
}
