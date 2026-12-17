import assert from 'node:assert/strict';
import { test } from 'node:test';
import { podiumOrder, podiumRevealCount } from '../src/lib/classroom/podium.ts';

test('podium reveals third, second, first without changing leaderboard order', () => {
 const entries = [1,2,3,4].map(rank => ({rank, nickname:`Student ${rank}`}));
 assert.deepEqual(podiumOrder(entries).map(entry => entry.rank), [3,2,1]);
 assert.deepEqual(entries.map(entry => entry.rank), [1,2,3,4]);
 assert.equal(podiumRevealCount(3, 0), 1);
 assert.equal(podiumRevealCount(3, 1999), 1);
 assert.equal(podiumRevealCount(3, 2000), 2);
 assert.equal(podiumRevealCount(3, 4000), 3);
});
test('small classes and refresh recovery never invent podium players', () => {
 assert.deepEqual(podiumOrder([{rank:1}]), [{rank:1}]);
 assert.deepEqual(podiumOrder([{rank:1},{rank:2}]).map(entry=>entry.rank), [2,1]);
 assert.equal(podiumRevealCount(0, 0), 0);
 assert.equal(podiumRevealCount(1, 0), 1);
 assert.equal(podiumRevealCount(3, 60000), 3);
});
