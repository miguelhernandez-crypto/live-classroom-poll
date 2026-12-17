import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readStudentJoin } from '../src/lib/validation/student.ts';

test('normalizes copied code and trimmed nickname', () => {
 assert.deepEqual(readStudentJoin(' xyz789 ', ' Alex '), { sessionCode: 'XYZ789', studentNickname: 'Alex' });
});
test('rejects ambiguous characters, malformed codes and empty nicknames', () => {
 for (const code of ['ABC01I', 'ABC', 'ABC2345', '<AB23>']) assert.ok(readStudentJoin(code, 'Alex').error);
 assert.ok(readStudentJoin('ABC234', '  ').error);
});
test('nickname length matches PostgreSQL Unicode character count', () => {
 assert.ok(!readStudentJoin('ABC234', '😀'.repeat(40)).error);
 assert.ok(readStudentJoin('ABC234', '😀'.repeat(41)).error);
});
