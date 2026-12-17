import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createSnapshotLoader } from '../src/lib/classroom/student-sync.ts';
const snapshot = (revision) => ({ session: { revision } });

test('late snapshot cannot replace a newer question fetch', async () => {
 const pending = []; const applied = [];
 const loader = createSnapshotLoader(() => new Promise(resolve => pending.push(resolve)), value => applied.push(value.session.revision), () => {});
 const first = loader.refresh(); const second = loader.refresh(2);
 pending[1](snapshot(2)); await second;
 pending[0](snapshot(1)); await first;
 assert.deepEqual(applied, [2]);
});
test('out-of-order events and reconnect snapshots never roll revision backward', async () => {
 let revision = 3; const applied = []; const statuses = [];
 const loader = createSnapshotLoader(async () => snapshot(revision), value => applied.push(value.session.revision), (ready, error) => statuses.push({ready, error}));
 await loader.refresh(3); revision = 1; await loader.refresh(1);
 assert.deepEqual(applied, [3]); assert.equal(statuses.at(-1).ready, false);
 revision = 4; await loader.refresh(); assert.deepEqual(applied, [3, 4]);
});
test('disconnect and unmount invalidate in-flight reads', async () => {
 let finish; const applied = [];
 const loader = createSnapshotLoader(() => new Promise(resolve => { finish = resolve; }), value => applied.push(value), () => {});
 const pending = loader.refresh(); loader.invalidate(); finish(snapshot(1)); await pending;
 const next = loader.refresh(); loader.dispose(); finish(snapshot(2)); await next;
 assert.deepEqual(applied, []);
});
test('failed snapshot keeps answers untrusted until successful recovery', async () => {
 let fail = true; const statuses = [];
 const loader = createSnapshotLoader(async () => { if (fail) throw new Error('Offline'); return snapshot(1); }, () => {}, (ready, error) => statuses.push({ ready, error }));
 await loader.refresh(); assert.deepEqual(statuses.at(-1), { ready: false, error: 'Offline' });
 fail = false; await loader.refresh(); assert.equal(statuses.at(-1).ready, true);
});
