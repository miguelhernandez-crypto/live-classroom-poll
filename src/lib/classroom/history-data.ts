import type { AnswerChoice, ClassroomResponse, ClassroomSession, Participant, Question } from "../../types/database.ts";

export type HistoryParticipant = Pick<Participant, "id" | "session_id" | "nickname" | "joined_at">;
export type HistoryResponse = Pick<ClassroomResponse, "id" | "session_id" | "participant_id" | "question_id" | "choice_id" | "submitted_at">;

/** Continue until an empty page: respects server row caps, including caps below our request size. */
export async function collectHistoryRows<Row>(readPage: (from: number, to: number) => PromiseLike<{ data: Row[] | null; error: unknown }>): Promise<Row[]> {
  const rows: Row[] = [];
  while (true) {
    const result = await readPage(rows.length, rows.length + 499);
    if (result.error || !result.data) throw new Error("Unable to load all session records.");
    if (!result.data.length) return rows;
    rows.push(...result.data);
  }
}

export function parseHistoryPage(value: string | undefined) {
  if (!value || !/^\d+$/.test(value)) return 1;
  const page = Number(value);
  return Number.isSafeInteger(page) && page >= 1 && page <= 100000 ? page : 1;
}

/** Historical records use the exact quiz revision referenced by the session. */
export function summarizeHistory(session: ClassroomSession, questions: Question[], choices: AnswerChoice[],
  participants: HistoryParticipant[], responses: HistoryResponse[], answerKey: Record<string, string>) {
  const roster = participants.filter((participant) => participant.session_id === session.id);
  const reached = questions.find((question) => question.id === session.current_question_id)?.position ?? -1;
  return questions.map((question) => {
    const options = choices.filter((choice) => choice.question_id === question.id);
    const optionIds = new Set(options.map((choice) => choice.id));
    const byParticipant = new Map(responses.filter((response) => response.session_id === session.id && response.question_id === question.id && optionIds.has(response.choice_id))
      .map((response) => [response.participant_id, response]));
    const correctChoice = options.find((choice) => choice.id === answerKey[question.id]) ?? null;
    const students = roster.map((participant) => {
      const response = byParticipant.get(participant.id);
      const choice = response ? options.find((option) => option.id === response.choice_id) ?? null : null;
      return { participant, choice, submittedAt: response?.submitted_at ?? null,
        result: !choice ? "No answer" : !correctChoice ? "Recorded" : choice.id === correctChoice.id ? "Correct" : "Incorrect" };
    });
    return { question, presented: question.position <= reached, correctChoice, students,
      counts: options.map((option) => ({ choice_id: option.id, label: option.label, position: option.position,
        count: students.filter((student) => student.choice?.id === option.id).length })) };
  });
}

export function formatHistoryDate(value: string) {
  return new Intl.DateTimeFormat("en-US", { dateStyle: "medium", timeStyle: "short", timeZone: "UTC" }).format(new Date(value)) + " UTC";
}
