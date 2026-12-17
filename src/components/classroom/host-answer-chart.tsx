import type { AnswerCount } from "@/types/database";

/** Counts come from the authorized snapshot, never accumulated from event deliveries. */
export function HostAnswerChart({ answers, live, saved = false }: { answers: AnswerCount[]; live: boolean; saved?: boolean }) {
  const total = answers.reduce((sum, answer) => sum + answer.count, 0);
  return <section className="host-answer-chart" aria-label="Answer counts">
    <h2>Class answers</h2>
    <p className="field-help">{saved ? "Saved answer totals for this session." : live ? "Updates live as students answer." : "Updating connection — showing the last received counts."}</p>
    <p>{total === 0 ? saved ? "No answers were submitted." : "Waiting for the first answer." : `${total} ${total === 1 ? "answer" : "answers"} received`}</p>
    <ul className="answer-count-list">{answers.map((answer) => {
      const percentage = total ? answer.count / total * 100 : 0;
      return <li key={answer.choice_id}>
        <div className="answer-count-label"><span><b>{String.fromCharCode(65 + answer.position)}.</b> {answer.label}</span><strong>{answer.count} <span className="sr-only">{answer.count === 1 ? "student" : "students"}</span></strong></div>
        <div className="answer-count-track" aria-hidden="true"><div className="answer-count-fill" style={{ width: `${percentage}%` }} /></div>
      </li>;
    })}</ul>
  </section>;
}
