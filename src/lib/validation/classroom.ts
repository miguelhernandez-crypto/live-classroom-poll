export type QuizDraft = { title: string; questions: { prompt: string; choices: string[]; correctIndex?: number | null }[] };
export type QuizActionState = { message: string; success?: boolean; version?: number; quizId?: string; conflict?: boolean };

export function isUuid(value: string) {
  return /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(value);
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

/** Validate/normalize without mutating the editor's unsaved inputs. */
export function validateQuizDraft(input: unknown): { success: true; data: QuizDraft } | { success: false; message: string } {
  if (!isRecord(input) || typeof input.title !== "string" || !input.title.trim() || input.title.trim().length > 100) {
    return { success: false, message: "Enter a quiz title between 1 and 100 characters." };
  }
  if (!Array.isArray(input.questions) || input.questions.length > 50) {
    return { success: false, message: "A quiz can contain up to 50 questions." };
  }
  const questions: QuizDraft["questions"] = [];
  for (const [index, question] of input.questions.entries()) {
    if (!isRecord(question) || typeof question.prompt !== "string" || !question.prompt.trim() || question.prompt.trim().length > 1000) {
      return { success: false, message: `Question ${index + 1} needs a prompt between 1 and 1,000 characters.` };
    }
    if (!Array.isArray(question.choices) || question.choices.length > 6) {
      return { success: false, message: `Question ${index + 1} can contain up to six choices.` };
    }
    const choices: string[] = [];
    for (const choice of question.choices) {
      if (typeof choice !== "string" || !choice.trim() || choice.trim().length > 300) {
        return { success: false, message: `Fill in or remove blank choices in question ${index + 1}. Each choice allows up to 300 characters.` };
      }
      choices.push(choice.trim());
    }
    const correctIndex = question.correctIndex;
    if (correctIndex !== undefined && correctIndex !== null &&
      (typeof correctIndex !== "number" || !Number.isInteger(correctIndex) || correctIndex < 0 || correctIndex >= choices.length)) {
      return { success: false, message: `Select a valid correct answer for question ${index + 1}.` };
    }
    questions.push({ prompt: question.prompt.trim(), choices,
      ...(correctIndex !== undefined ? { correctIndex: correctIndex as number | null } : {}) });
  }
  return { success: true, data: { title: input.title.trim(), questions } };
}

export function readQuizSubmission(form: FormData) {
  const payload = form.get("payload");
  const quizId = form.get("quizId");
  const rawVersion = form.get("version");
  if (typeof payload !== "string" || typeof quizId !== "string" || typeof rawVersion !== "string") {
    return { success: false as const, message: "Invalid quiz submission." };
  }
  const version = rawVersion === "" ? null : Number(rawVersion);
  if (quizId ? !isUuid(quizId) || version === null || !Number.isSafeInteger(version) || version < 1 : version !== null) {
    return { success: false as const, message: "Invalid quiz ID or version. Open the saved quiz again." };
  }
  let input: unknown;
  try { input = JSON.parse(payload); } catch { return { success: false as const, message: "Invalid quiz data." }; }
  const draft = validateQuizDraft(input);
  if (!draft.success) return draft;
  return { success: true as const, data: draft.data, quizId: quizId || null, version };
}
