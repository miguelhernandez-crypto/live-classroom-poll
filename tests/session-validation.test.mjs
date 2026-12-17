import assert from "node:assert/strict";
import test from "node:test";
import { readSessionTarget, readSessionIntent } from "../src/lib/validation/sessions.ts";
import { generateJoinCode } from "../src/lib/classroom/join-code.ts";

function form(fields) {
  const value = new FormData();
  for (const [key, field] of Object.entries(fields)) value.set(key, field);
  return value;
}
const id = "00000000-0000-4000-8000-000000000001";

test("session target allows initial revision zero but quiz hosting requires a positive version", () => {
  assert.deepEqual(readSessionTarget(form({ sessionId: id, revision: "0" }), "sessionId", "revision"), { id, version: 0 });
  assert.equal(readSessionTarget(form({ quizId: id, version: "0" }), "quizId", "version"), null);
  assert.deepEqual(readSessionTarget(form({ quizId: id, version: "2" }), "quizId", "version"), { id, version: 2 });
});
test("malformed IDs, files, missing and invalid revisions are rejected", () => {
  for (const revision of ["", " ", "-1", "1.2", "Infinity", "1e2", "no", "9007199254740992"]) {
    assert.equal(readSessionTarget(form({ sessionId: id, revision }), "sessionId", "revision"), null);
  }
  assert.equal(readSessionTarget(form({ sessionId: "bad", revision: "0" }), "sessionId", "revision"), null);
  assert.equal(readSessionTarget(new FormData(), "sessionId", "revision"), null);
  const upload = form({ revision: "0" }); upload.set("sessionId", new Blob([id]), "id.txt");
  assert.equal(readSessionTarget(upload, "sessionId", "revision"), null);
});
test("only fixed forward session controls are accepted", () => {
  for (const intent of ["start", "next", "end"]) assert.equal(readSessionIntent(form({ intent })), intent);
  for (const intent of ["previous", "reopen", "delete", ""]) assert.equal(readSessionIntent(form({ intent })), null);
});
test("generated server codes have six unambiguous uppercase characters", () => {
  for (let index = 0; index < 50; index++) assert.match(generateJoinCode(), /^[A-HJ-NP-Z2-9]{6}$/);
});
