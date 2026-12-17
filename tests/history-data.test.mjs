import { test } from 'node:test';
import assert from 'node:assert/strict';
import { collectHistoryRows, parseHistoryPage, summarizeHistory } from '../src/lib/classroom/history-data.ts';

test('loads more than 1000 responses even when server caps pages below requested range', async () => {
 const source = Array.from({length: 1250}, (_, id) => ({id}));
 const rows = await collectHistoryRows(async (from, to) => ({ data: source.slice(from, Math.min(to + 1, from + 200)), error: null }));
 assert.equal(rows.length, 1250);
 assert.deepEqual(rows, source);
});
test('a failed history page rejects instead of showing incomplete totals', async () => {
 await assert.rejects(collectHistoryRows(async from => from === 0 ? {data:[1,2],error:null} : {data:null,error:{message:'offline'}}), /Unable to load all session records/);
});
test('history pagination rejects malformed and unbounded page input', () => {
 for (const value of [undefined,'','0','-1','1.5','bad','100001','9007199254740992']) assert.equal(parseHistoryPage(value), 1);
 assert.equal(parseHistoryPage('2'), 2);
});
const questions = [{id:'q1',quiz_id:'old',prompt:'Original wording',position:0},{id:'q2',quiz_id:'old',prompt:'Not reached',position:1}];
const choices = [{id:'a',question_id:'q1',label:'Original A',position:0},{id:'b',question_id:'q1',label:'Original B',position:1}];
const participants = ['One','Two','Three'].map((nickname,id) => ({id:String(id),session_id:'s',nickname,joined_at:'2026-01-01T00:00:00Z'}));
const responses = [
 {id:'r1',session_id:'s',participant_id:'0',question_id:'q1',choice_id:'a',submitted_at:'2026-01-01T00:00:01Z'},
 {id:'r2',session_id:'s',participant_id:'1',question_id:'q1',choice_id:'b',submitted_at:'2026-01-01T00:00:02Z'},
 {id:'r3',session_id:'another-session',participant_id:'2',question_id:'q1',choice_id:'a',submitted_at:'2026-01-01T00:00:03Z'},
];
test('saved wording, correct/wrong/missing responses and not-presented questions remain distinct', () => {
 const result = summarizeHistory({id:'s',current_question_id:'q1'}, questions, choices, participants, responses, {q1:'a'});
 assert.equal(result[0].question.prompt, 'Original wording');
 assert.deepEqual(result[0].counts.map(choice => choice.count), [1,1]);
 assert.deepEqual(result[0].students.map(student => student.result), ['Correct','Incorrect','No answer']);
 assert.equal(result[1].presented, false);
 assert.equal(result[0].correctChoice.label, 'Original A');
});
test('older ungraded questions are recorded without invented correct answers', () => {
 const result = summarizeHistory({id:'s',current_question_id:'q1'}, questions, choices, participants, responses, {});
 assert.equal(result[0].correctChoice, null);
 assert.equal(result[0].students[0].result, 'Recorded');
 const lobbyEnd = summarizeHistory({id:'s',current_question_id:null}, questions, choices, [], [], {});
 assert.ok(lobbyEnd.every(question => !question.presented));
});
