import { test } from 'node:test';
import assert from 'node:assert/strict';
import { remainingRoundSeconds } from '../src/lib/classroom/round-clock.ts';
import { validateQuizDraft } from '../src/lib/validation/classroom.ts';
const now = '2026-12-17T12:00:00.000Z';
const deadline = '2026-12-17T12:00:30.000Z';

test('round counts 30 seconds from server time and closes exactly at deadline', () => {
 assert.equal(remainingRoundSeconds(deadline, now, 0), 30);
 assert.equal(remainingRoundSeconds(deadline, now, 29001), 1);
 assert.equal(remainingRoundSeconds(deadline, now, 30000), 0);
 assert.equal(remainingRoundSeconds(deadline, now, 40000), 0);
});
test('late join and reload use remaining server deadline rather than restarting a round', () => {
 assert.equal(remainingRoundSeconds(deadline, '2026-12-17T12:00:23.000Z', 0), 7);
 assert.equal(remainingRoundSeconds(deadline, '2026-12-17T12:00:31.000Z', 0), 0);
 assert.equal(remainingRoundSeconds(null, now, 0), null);
});
test('answer key is one existing choice index, with null allowed only as unfinished draft', () => {
 const quiz = (correctIndex) => ({ title: 'Quiz', questions: [{ prompt: 'Question?', choices: ['A', 'B'], correctIndex }] });
 for (const key of [0, 1, null]) assert.equal(validateQuizDraft(quiz(key)).success, true);
 for (const key of [-1, 2, 0.5, '0', true, [], {}]) assert.equal(validateQuizDraft(quiz(key)).success, false);
 assert.equal(validateQuizDraft(quiz(1)).data.questions[0].correctIndex, 1);
});
