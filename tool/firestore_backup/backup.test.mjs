// node --test backup.test.mjs            (unit tests)
// The round trip through Firestore runs when FIRESTORE_EMULATOR_HOST is set:
//   npm test   (in this folder; starts the emulator)

import assert from 'node:assert/strict';
import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';

import {
  DEFAULT_PUBKEY,
  decrypt,
  encrypt,
  exportAll,
  firestoreClient,
  main,
  restoreAll,
  serialize,
} from './backup.mjs';

const { publicKey, privateKey } = crypto.generateKeyPairSync('rsa', {
  modulusLength: 2048,
  publicKeyEncoding: { type: 'spki', format: 'pem' },
  privateKeyEncoding: { type: 'pkcs8', format: 'pem' },
});

test('encrypt then decrypt gives the same bytes back', () => {
  const plain = Buffer.from(JSON.stringify({ hello: 'สวัสดี', n: [1, 2, 3] }));
  const file = encrypt(plain, publicKey);
  assert.deepEqual(decrypt(file, privateKey), plain);
});

test('the file does not contain the data in the clear', () => {
  const plain = Buffer.from('{"note":"ค่ากาแฟ","amount":"95.00"}'.repeat(20));
  const file = encrypt(plain, publicKey);
  assert.equal(file.includes(Buffer.from('amount')), false);
  assert.equal(file.includes(Buffer.from('95.00')), false);
});

test('a changed byte is refused, not decrypted to wrong data', () => {
  const file = encrypt(Buffer.from('{"a":1}'), publicKey);
  const bad = Buffer.from(file);
  bad[bad.length - 1] ^= 1;
  assert.throws(() => decrypt(bad, privateKey));
});

test('another key cannot open it', () => {
  const other = crypto.generateKeyPairSync('rsa', {
    modulusLength: 2048,
    privateKeyEncoding: { type: 'pkcs8', format: 'pem' },
    publicKeyEncoding: { type: 'spki', format: 'pem' },
  });
  const file = encrypt(Buffer.from('{"a":1}'), publicKey);
  assert.throws(() => decrypt(file, other.privateKey));
});

test('the public key in the repository is a 4096-bit RSA key, and no private key is', () => {
  const key = crypto.createPublicKey(fs.readFileSync(DEFAULT_PUBKEY, 'utf8'));
  assert.equal(key.asymmetricKeyType, 'rsa');
  assert.equal(key.asymmetricKeyDetails.modulusLength, 4096);
  const dir = path.dirname(fileURLToPath(import.meta.url));
  for (const f of fs.readdirSync(dir)) {
    assert.equal(
      fs.readFileSync(path.join(dir, f), 'utf8').includes('PRIVATE KEY-----'),
      f === 'backup.test.mjs', // this file only names the marker
      f,
    );
  }
});

test('export walks every collection, subcollection and parent-only document', async () => {
  const docs = 'projects/p/databases/(default)/documents';
  const tree = {
    '': ['guests', 'users'],
    guests: [{ id: 'G-1', fields: { username: { stringValue: 'A' } } }],
    'guests/G-1': ['keys'],
    'guests/G-1/keys': [{ id: 'k1', fields: { v: { integerValue: '1' } } }],
    users: [{ id: 'u1', missing: true }],
    'users/u1': ['transactions'],
    'users/u1/transactions': [{ id: 't1', fields: { amount: { doubleValue: 95 } } }],
  };
  const fakeFetch = async (url, init) => {
    const u = new URL(url);
    const rel = decodeURIComponent(u.pathname).split(`${docs}`)[1].replace(/^\//, '');
    let body;
    if (rel.endsWith(':listCollectionIds')) {
      const parent = rel.replace(/:listCollectionIds$/, '');
      body = { collectionIds: (tree[parent] ?? []).filter((x) => typeof x === 'string') };
    } else {
      assert.equal(u.searchParams.get('showMissing'), 'true');
      assert.equal(init.method, 'GET');
      body = {
        documents: (tree[rel] ?? []).map((d) =>
          d.missing
            ? { name: `${docs}/${rel}/${d.id}` }
            : { name: `${docs}/${rel}/${d.id}`, fields: d.fields, createTime: 'x' },
        ),
      };
    }
    return { ok: true, json: async () => body };
  };
  const client = firestoreClient({ project: 'p', token: 't', fetchFn: fakeFetch });
  const out = await exportAll(client);
  assert.deepEqual(out, [
    { path: 'guests/G-1', fields: { username: { stringValue: 'A' } } },
    { path: 'guests/G-1/keys/k1', fields: { v: { integerValue: '1' } } },
    { path: 'users/u1', fields: null },
    { path: 'users/u1/transactions/t1', fields: { amount: { doubleValue: 95 } } },
  ]);
});

test('an error from Firestore does not echo the answer body', async () => {
  const client = firestoreClient({
    project: 'p',
    token: 't',
    fetchFn: async () => ({ ok: false, status: 403, text: async () => 'secret data' }),
  });
  await assert.rejects(exportAll(client), (e) => {
    assert.equal(e.message.includes('secret'), false);
    assert.match(e.message, /403/);
    return true;
  });
});

test('restore refuses a real project without the explicit flag', async () => {
  const saved = process.env.FIRESTORE_EMULATOR_HOST;
  delete process.env.FIRESTORE_EMULATOR_HOST;
  try {
    await assert.rejects(
      main(['restore', '--in', 'x.json', '--project', 'expense-tracker-b6ec8']),
      /yes-overwrite-production/,
    );
  } finally {
    if (saved !== undefined) process.env.FIRESTORE_EMULATOR_HOST = saved;
  }
});

// --------------------------------------------------- against the emulator

const emulator = process.env.FIRESTORE_EMULATOR_HOST;

test('round trip: export, encrypt, decrypt, restore into an empty project', { skip: !emulator }, async () => {
  const from = firestoreClient({ project: 'demo-backup-from', emulatorHost: emulator });
  const to = firestoreClient({ project: 'demo-backup-to', emulatorHost: emulator });
  const seed = [
    { path: 'guests/G-a', fields: { username: { stringValue: 'ทดสอบ' }, owners: { arrayValue: { values: [{ stringValue: 'uid1' }] } } } },
    { path: 'guests/G-a/keys/k', fields: { joinKey: { stringValue: 'abc' } } },
    { path: 'guests/G-a/transactions/t1', fields: { amount: { doubleValue: 95.5 }, at: { timestampValue: '2026-12-12T06:00:00Z' } } },
    // users/u1 itself has no fields: only its subcollection.
    { path: 'users/u1/settings/preferences', fields: { theme: { stringValue: 'dark' } } },
  ];
  await restoreAll(from, seed);

  const taken = await exportAll(from);
  assert.deepEqual(
    taken.map((d) => d.path),
    ['guests/G-a', 'guests/G-a/keys/k', 'guests/G-a/transactions/t1', 'users/u1', 'users/u1/settings/preferences'],
  );
  assert.equal(taken.find((d) => d.path === 'users/u1').fields, null);

  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'ktbk-'));
  const enc = path.join(dir, 'b.ktbk');
  fs.writeFileSync(enc, encrypt(Buffer.from(serialize('demo-backup-from', taken)), publicKey));
  const back = JSON.parse(decrypt(fs.readFileSync(enc), privateKey));
  fs.rmSync(dir, { recursive: true, force: true });

  assert.equal(await restoreAll(to, back.documents), 4);
  const restored = await exportAll(to);
  assert.deepEqual(restored, taken);
});
