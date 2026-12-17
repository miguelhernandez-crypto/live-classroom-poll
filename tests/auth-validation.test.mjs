import assert from "node:assert/strict";
import test from "node:test";
import { validateAuthInput } from "../src/lib/validation/auth.ts";

function registration(overrides = {}) {
  const form = new FormData();
  for (const [key, value] of Object.entries({
    name: " Student ", email: " Student@Example.com ",
    password: "secret", confirmPassword: "secret", ...overrides,
  })) form.set(key, value);
  return form;
}

test("registration accepts the chosen six-character minimum and normalizes identity", () => {
  const result = validateAuthInput(registration(), "register");
  assert.equal(result.success, true);
  assert.equal(result.data.name, "Student");
  assert.equal(result.data.email, "student@example.com");
});

test("server rejects short passwords even when browser validation is bypassed", () => {
  const result = validateAuthInput(registration({ password: "short", confirmPassword: "short" }), "register");
  assert.equal(result.success, false);
  assert.match(result.state.message, /at least 6/);
  assert.equal(JSON.stringify(result.state).includes("short"), false);
});

test("server rejects empty or oversized names and malformed emails", () => {
  for (const overrides of [{ name: " " }, { name: "a".repeat(101) }, { email: "no-address" }, { email: "a @example.com" }]) {
    assert.equal(validateAuthInput(registration(overrides), "register").success, false);
  }
});

test("confirmation must match exactly and passwords are not trimmed", () => {
  assert.equal(validateAuthInput(registration({ confirmPassword: "different" }), "register").success, false);
  const result = validateAuthInput(registration({ password: " secret ", confirmPassword: " secret " }), "register");
  assert.equal(result.success, true);
  assert.equal(result.data.password, " secret ");
});

test("file uploads cannot substitute for authentication strings", () => {
  const form = registration();
  form.set("password", new Blob(["secret"]), "password.txt");
  assert.equal(validateAuthInput(form, "register").success, false);
});

test("login does not require registration-only fields", () => {
  const form = new FormData();
  form.set("email", "student@example.com");
  form.set("password", "secret");
  assert.equal(validateAuthInput(form, "login").success, true);
  form.delete("password");
  assert.equal(validateAuthInput(form, "login").success, false);
});
