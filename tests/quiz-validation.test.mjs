import assert from "node:assert/strict";
import test from "node:test";
import { validateQuizDraft, readQuizSubmission } from "../src/lib/validation/classroom.ts";

const draft = () => ({ title: " Web basics ", questions: [{ prompt: " What does HTML describe? ", choices: [" Structure ", " Presentation "] }] });
function submission(payload = draft(), quizId = "", version = "") {
  const form = new FormData();
  form.set("payload", JSON.stringify(payload)); form.set("quizId", quizId); form.set("version", version);
  return form;
}

test("quiz normalization preserves ordering and does not mutate input", () => {
  const input = draft();
  const result = validateQuizDraft(input);
  assert.equal(result.success, true);
  assert.deepEqual(result.data, { title: "Web basics", questions: [{ prompt: "What does HTML describe?", choices: ["Structure", "Presentation"] }] });
  assert.equal(input.title, " Web basics ");
});
test("incomplete drafts may contain zero questions or zero choices", () => {
  for (const questions of [[], [{ prompt: "To finish later", choices: [] }]]) {
    assert.equal(validateQuizDraft({ title: "Draft", questions }).success, true);
  }
});
test("quiz validation rejects malformed structures and blank text", () => {
  for (const input of [null, [], { title: "" }, { title: "Q", questions: null },
    { title: "Q", questions: [null] }, { title: "Q", questions: [{ prompt: " ", choices: [] }] },
    { title: "Q", questions: [{ prompt: "Q", choices: [" "] }] },
    { title: "Q", questions: [{ prompt: "Q", choices: [42] }] },
    { title: "Q", questions: [{ prompt: "Q", choices: {} }] }]) {
    assert.equal(validateQuizDraft(input).success, false);
  }
});
test("documented title/prompt/choice and count limits are enforced", () => {
  assert.equal(validateQuizDraft({ title: "Q".repeat(101), questions: [] }).success, false);
  assert.equal(validateQuizDraft({ title: "Q", questions: [{ prompt: "Q".repeat(1001), choices: [] }] }).success, false);
  assert.equal(validateQuizDraft({ title: "Q", questions: [{ prompt: "Q", choices: ["A".repeat(301)] }] }).success, false);
  assert.equal(validateQuizDraft({ title: "Q", questions: Array.from({ length: 51 }, () => ({ prompt: "Q", choices: [] })) }).success, false);
  assert.equal(validateQuizDraft({ title: "Q", questions: [{ prompt: "Q", choices: Array(7).fill("A") }] }).success, false);
  assert.equal(validateQuizDraft({ title: "Q".repeat(100), questions: Array.from({ length: 50 }, () => ({ prompt: "Q".repeat(1000), choices: Array(6).fill("A".repeat(300)) })) }).success, true);
});
test("new and existing submissions distinguish expected versions", () => {
  assert.equal(readQuizSubmission(submission()).success, true);
  assert.equal(readQuizSubmission(submission(draft(), "", "1")).success, false);
  const id = "00000000-0000-4000-8000-000000000001";
  assert.equal(readQuizSubmission(submission(draft(), id, "2")).version, 2);
  for (const version of ["", "0", "-1", "1.5", "no", "Infinity"]) {
    assert.equal(readQuizSubmission(submission(draft(), id, version)).success, false);
  }
  assert.equal(readQuizSubmission(submission(draft(), "bad-id", "1")).success, false);
});
test("invalid JSON and uploaded files cannot substitute for quiz data", () => {
  const form = submission(); form.set("payload", "{broken");
  assert.equal(readQuizSubmission(form).success, false);
  form.set("payload", new Blob(["{}"]), "quiz.json");
  assert.equal(readQuizSubmission(form).success, false);
});
