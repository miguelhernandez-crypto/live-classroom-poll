"use client";

import Link from "next/link";
import { useActionState, useState } from "react";
import { saveQuiz } from "@/actions/classroom/quizzes";
import type { QuizDraft, QuizActionState } from "@/lib/validation/classroom";
import { QuizSessionActions } from "./host-session";

type Props = { initialDraft: QuizDraft; quizId?: string; initialVersion?: number; libraryId?: string; hasHistory?: boolean; justSaved?: boolean; activeSessionId?: string };
type EditableQuestion = QuizDraft["questions"][number] & { key: string };

export function QuizEditor({ initialDraft, quizId, initialVersion, libraryId, hasHistory = false, justSaved = false, activeSessionId }: Props) {
  const [title, setTitle] = useState(initialDraft.title);
  // Stable local keys preserve focus when questions move. They are not database IDs.
  const [questions, setQuestions] = useState<EditableQuestion[]>(() => initialDraft.questions.map((question, index) => ({ ...question, key: `saved-${index}` })));
  const [currentQuizId, setCurrentQuizId] = useState(quizId);
  const [version, setVersion] = useState(initialVersion);
  const [savedDraft, setSavedDraft] = useState(JSON.stringify({ title: initialDraft.title, questions: initialDraft.questions.map(({ prompt, choices, correctIndex }) => ({ prompt, choices, correctIndex: correctIndex ?? null })) }));
  const [state, action, pending] = useActionState<QuizActionState, FormData>(async (previous, form) => {
    const result = await saveQuiz(previous, form);
    if (result.success && result.version) {
      setVersion(result.version);
      if (result.quizId) setCurrentQuizId(result.quizId);
      const submitted = form.get("payload");
      if (typeof submitted === "string") setSavedDraft(submitted);
    }
    return result;
  }, { message: justSaved ? "Quiz saved." : "", success: justSaved });

  function updateQuestion(index: number, updates: Partial<EditableQuestion>) {
    setQuestions((current) => current.map((question, position) => position === index ? { ...question, ...updates } : question));
  }

  function moveQuestion(index: number, direction: -1 | 1) {
    setQuestions((current) => {
      const next = [...current];
      const destination = index + direction;
      if (destination < 0 || destination >= next.length) return current;
      [next[index], next[destination]] = [next[destination], next[index]];
      return next;
    });
  }

  const draft: QuizDraft = { title, questions: questions.map(({ prompt, choices, correctIndex }) => ({ prompt, choices, correctIndex: correctIndex ?? null })) };
  const complete = questions.length > 0 && questions.every((question) => question.prompt.trim() && question.choices.length >= 2 && question.choices.every((choice) => choice.trim()) && question.correctIndex != null && question.correctIndex >= 0 && question.correctIndex < question.choices.length);
  const dirty = JSON.stringify(draft) !== savedDraft;

  return (
    <><form action={action} className="quiz-editor">
      <input type="hidden" name="payload" value={JSON.stringify(draft)} />
      <input type="hidden" name="quizId" value={currentQuizId ?? ""} />
      <input type="hidden" name="version" value={version ?? ""} />
      {hasHistory && <p className="availability-notice" role="status">Edit and reuse this quiz for your next class. Previous sessions keep their original questions, answers and scores.</p>}
      <fieldset disabled={pending} className="editor-fields">
        <section className="editor-card">
          <label htmlFor="quiz-title" className="form-label">Quiz title</label>
          <input id="quiz-title" className="form-input" value={title} onChange={(event) => setTitle(event.target.value)} required maxLength={100} placeholder="For example, Introduction to web development" />
          <p className="field-help">Give your quiz a title you’ll recognize in your library.</p>
        </section>
        <div className="editor-section-heading"><h2>Questions <span>({questions.length}/50)</span></h2><p>Add questions in the order you want to present them.</p></div>
        {questions.length === 0 && <div className="editor-empty"><p>No questions yet. Add your first question, or save the title as a draft.</p></div>}
        {questions.map((question, index) => (
          <section key={question.key} className="editor-card" aria-labelledby={`question-heading-${question.key}`}>
            <div className="question-controls"><h3 id={`question-heading-${question.key}`}>Question {index + 1}</h3><div>
              <button type="button" className="editor-small-button" onClick={() => moveQuestion(index, -1)} disabled={index === 0} aria-label={`Move question ${index + 1} up`}>Up</button>
              <button type="button" className="editor-small-button" onClick={() => moveQuestion(index, 1)} disabled={index === questions.length - 1} aria-label={`Move question ${index + 1} down`}>Down</button>
              <button type="button" className="editor-small-button danger-text" onClick={() => setQuestions((current) => current.filter((item) => item.key !== question.key))} aria-label={`Remove question ${index + 1}`}>Remove</button>
            </div></div>
            <label className="form-label" htmlFor={`prompt-${question.key}`}>Question text</label>
            <textarea id={`prompt-${question.key}`} className="form-input" rows={3} value={question.prompt} required maxLength={1000} onChange={(event) => updateQuestion(index, { prompt: event.target.value })} placeholder="What would you like to ask?" />
            <p className="choices-heading">Answer choices <span>({question.choices.length}/6)</span></p>
            {question.choices.map((choice, choiceIndex) => (
              <div key={choiceIndex} className="choice-editor-row">
                <label htmlFor={`choice-${question.key}-${choiceIndex}`} className="choice-letter"><span className="sr-only">Question {index + 1}, choice </span>{String.fromCharCode(65 + choiceIndex)}</label>
                <input id={`choice-${question.key}-${choiceIndex}`} className="form-input" required maxLength={300} value={choice} onChange={(event) => updateQuestion(index, { choices: question.choices.map((text, position) => position === choiceIndex ? event.target.value : text) })} placeholder={`Choice ${String.fromCharCode(65 + choiceIndex)}`} />
                <label className="correct-choice-control"><input type="radio" name={`correct-${question.key}`} checked={question.correctIndex === choiceIndex} onChange={() => updateQuestion(index, { correctIndex: choiceIndex })} /> Correct<span className="sr-only"> answer: choice {String.fromCharCode(65 + choiceIndex)}</span></label>
                <button type="button" className="editor-small-button" onClick={() => updateQuestion(index, { choices: question.choices.filter((_, position) => position !== choiceIndex), correctIndex: question.correctIndex === choiceIndex ? null : question.correctIndex != null && question.correctIndex > choiceIndex ? question.correctIndex - 1 : question.correctIndex })} aria-label={`Remove choice ${String.fromCharCode(65 + choiceIndex)} from question ${index + 1}`}>Remove</button>
              </div>
            ))}
            <button type="button" className="text-link" disabled={question.choices.length >= 6} onClick={() => updateQuestion(index, { choices: [...question.choices, ""] })}>Add answer choice</button>
            <p className="field-help">Each question needs 2–6 choices and one marked correct answer before hosting. Students get up to 30 seconds. Faster correct answers earn more points (500–1,000). You can save fewer while drafting.</p>
          </section>
        ))}
        <button type="button" className="button button-secondary add-question" disabled={questions.length >= 50} onClick={() => setQuestions((current) => [...current, { key: crypto.randomUUID(), prompt: "", choices: ["", ""], correctIndex: null }])}>Add question</button>
      </fieldset>
      <div className="editor-save">
        <div><strong>{complete ? "Questions and choices are filled in" : "Draft in progress"}</strong><p>{complete ? "Save your latest changes." : "You can return to finish your quiz later."}</p></div>
        <button type="submit" className="button" disabled={pending}>{pending ? "Saving…" : quizId ? "Save changes" : "Save quiz"}</button>
      </div>
      {state.message && (!dirty || !state.success) && <p className={state.success ? "save-success" : "save-error"} role={state.success ? "status" : "alert"}>{state.message}</p>}
      {state.conflict && quizId && <Link className="text-link" href={`/host/quizzes/${libraryId ?? quizId}`} target="_blank" rel="noopener noreferrer">Open saved version in another tab</Link>}
    </form>
    {currentQuizId && version && <QuizSessionActions quizId={currentQuizId} version={version} disabled={pending || dirty || !complete} activeSessionId={activeSessionId} />}
    </>
  );
}
