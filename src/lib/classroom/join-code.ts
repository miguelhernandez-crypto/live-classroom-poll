import { randomInt } from "node:crypto";

/** Server-only cryptographic sampling; the database is the uniqueness authority. */
export function generateJoinCode() {
  const alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
  return Array.from({ length: 6 }, () => alphabet[randomInt(alphabet.length)]).join("");
}
