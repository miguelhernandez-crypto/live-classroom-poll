import { isUuid } from "./classroom.ts";

export type SessionActionState = { message: string; conflict?: boolean };
export type SessionIntent = "start" | "next" | "end";

/** IDs/revisions are validated on the server; the RPC independently checks ownership. */
export function readSessionTarget(form: FormData, idField: "quizId" | "sessionId", versionField: "version" | "revision") {
  const id = form.get(idField);
  const raw = form.get(versionField);
  if (typeof id !== "string" || !isUuid(id) || typeof raw !== "string" || !/^\d+$/.test(raw)) return null;
  const version = Number(raw);
  if (!Number.isSafeInteger(version) || version < (versionField === "version" ? 1 : 0)) return null;
  return { id, version };
}

export function readSessionIntent(form: FormData): SessionIntent | null {
  const intent = form.get("intent");
  return intent === "start" || intent === "next" || intent === "end" ? intent : null;
}
