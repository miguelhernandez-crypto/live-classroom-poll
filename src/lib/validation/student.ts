/** Count Unicode characters like PostgreSQL char_length, including emoji. */
export function readStudentJoin(code: string, nickname: string) {
  const sessionCode = code.trim().toUpperCase();
  const studentNickname = nickname.trim();
  if (!/^[A-HJ-NP-Z2-9]{6}$/.test(sessionCode)) return { error: "Enter the six-character code shown by your host." } as const;
  if ([...studentNickname].length < 1 || [...studentNickname].length > 40) return { error: "Enter a nickname of 1 to 40 characters." } as const;
  return { sessionCode, studentNickname } as const;
}
