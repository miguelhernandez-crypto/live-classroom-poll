import assert from "node:assert/strict";
import test from "node:test";
import { isPermanentHost } from "../src/lib/validation/host.ts";

test("verified permanent email identity can enter host space", () => {
  assert.equal(isPermanentHost({ id: "registered-user", email: "host@example.invalid", is_anonymous: false }), true);
});

test("missing, anonymous and unclassified identities cannot enter host space", () => {
  for (const user of [null, undefined, { id: "guest", is_anonymous: true },
    { id: "guest", email: "host@example.invalid", is_anonymous: true },
    { id: "unknown", email: "host@example.invalid" },
    { id: "no-email", is_anonymous: false },
    { id: "", email: "host@example.invalid", is_anonymous: false }]) {
    assert.equal(isPermanentHost(user), false);
  }
});

test("user-editable metadata does not grant host access", () => {
  assert.equal(isPermanentHost({ id: "guest", is_anonymous: true,
    user_metadata: { is_anonymous: false, role: "host", email: "host@example.invalid" } }), false);
});
