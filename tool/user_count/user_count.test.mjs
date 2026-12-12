import assert from 'node:assert/strict';
import test from 'node:test';

import { countWorkspaces, transactionDate } from './user_count.mjs';

const now = new Date('2026-12-12T12:00:00.000Z');

test('counts guest and member workspaces without exposing their identifiers', () => {
  const counts = countWorkspaces([
    { path: 'guests/G-secret', fields: { username: { stringValue: 'private' } } },
    { path: 'guests/G-secret/transactions/t1', fields: { date: { stringValue: '2026-12-10T12:00:00.000Z' } } },
    { path: 'guests/G-old', fields: {} },
    { path: 'guests/G-old/transactions/t2', fields: { date: { stringValue: '2026-11-01T00:00:00.000Z' } } },
    // A user workspace may be a parent-only document that has subcollections.
    { path: 'users/U-private', fields: null },
    { path: 'users/U-private/transactions/t3', fields: { date: { timestampValue: '2026-12-12T11:00:00.000Z' } } },
    { path: 'users/U-idle', fields: { displayName: { stringValue: 'private' } } },
    { path: 'users/U-idle/transactions/t4', fields: { date: { stringValue: '2026-11-01T00:00:00.000Z' } } },
  ], { now });

  assert.deepEqual(counts, {
    guests: { total: 2, active7Days: 1, active30Days: 1 },
    users: { total: 2, active7Days: 1, active30Days: 1 },
  });
  assert.equal(JSON.stringify(counts).includes('U-private'), false);
});

test('keeps the rolling window exclusive at its start and ignores future or invalid dates', () => {
  assert.equal(transactionDate({ date: { stringValue: 'not a date' } }), null);
  const counts = countWorkspaces([
    { path: 'guests/G-1/transactions/at-boundary', fields: { date: { stringValue: '2026-12-05T12:00:00.000Z' } } },
    { path: 'guests/G-2/transactions/future', fields: { date: { stringValue: '2026-12-13T12:00:00.000Z' } } },
    { path: 'guests/G-3/transactions/no-date', fields: {} },
  ], { now });
  assert.deepEqual(counts.guests, { total: 3, active7Days: 0, active30Days: 1 });
});

test('counts each workspace once when it has multiple recent transactions', () => {
  const counts = countWorkspaces([
    { path: 'users/U-1/transactions/a', fields: { date: { stringValue: '2026-12-12T10:00:00.000Z' } } },
    { path: 'users/U-1/transactions/b', fields: { date: { stringValue: '2026-12-11T10:00:00.000Z' } } },
  ], { now });
  assert.deepEqual(counts.users, { total: 1, active7Days: 1, active30Days: 1 });
});

// This test writes synthetic data only to a Firestore emulator. The emulator
// variable must point at a local demo project; production is never a fallback.
const emulator = process.env.FIRESTORE_EMULATOR_HOST;
test('counts synthetic guest/member activity from Firestore emulator', { skip: !emulator }, async () => {
  const { exportAll, firestoreClient, restoreAll } = await import('../firestore_backup/backup.mjs');
  const project = 'demo-keeptang-user-count';
  const client = firestoreClient({ project, emulatorHost: emulator });
  const now = new Date();
  const recent = new Date(now.getTime() - 2 * 86400000).toISOString();
  const old = new Date(now.getTime() - 45 * 86400000).toISOString();
  await restoreAll(client, [
    { path: 'guests/G-test', fields: { username: { stringValue: 'synthetic' } } },
    { path: 'guests/G-test/transactions/t1', fields: { date: { stringValue: recent } } },
    { path: 'guests/G-old', fields: { username: { stringValue: 'synthetic' } } },
    { path: 'guests/G-old/transactions/t2', fields: { date: { stringValue: old } } },
    { path: 'users/U-test/transactions/t3', fields: { date: { stringValue: recent } } },
  ]);

  const result = countWorkspaces(await exportAll(client), { now });
  assert.equal(result.guests.total, 2);
  assert.equal(result.guests.active7Days, 1);
  assert.equal(result.guests.active30Days, 1);
  assert.equal(result.users.total, 1);
  assert.equal(result.users.active7Days, 1);
  assert.equal(result.users.active30Days, 1);
});
