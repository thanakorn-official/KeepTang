// Security regression tests for ../../firestore.rules.
// Run: npm test (starts the Firestore Emulator, project demo-keeptang).
// Only emulator data is used: no real project, no real user data.
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, test } from 'node:test';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  arrayUnion,
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  setDoc,
  updateDoc,
} from 'firebase/firestore';

const KEY = 'k'.repeat(16) + '0123456789abcdef'; // 32 chars
let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-keeptang',
    firestore: { rules: readFileSync(process.env.RULES_FILE ?? '../../firestore.rules', 'utf8') },
  });
});
after(() => env.cleanup());
beforeEach(() => env.clearFirestore());

const as = (uid) => env.authenticatedContext(uid).firestore();
const anon = () => env.unauthenticatedContext().firestore();

/** Seeds data with rules off. */
async function seed(fn) {
  await env.withSecurityRulesDisabled((ctx) => fn(ctx.firestore()));
}

async function seedOwnedGuest() {
  await seed(async (db) => {
    await setDoc(doc(db, 'guests/G-1'), { username: 'Alice', owners: ['alice'] });
    await setDoc(doc(db, `guests/G-1/keys/${KEY}`), { createdAt: 1 });
    await setDoc(doc(db, 'guests/G-1/transactions/t1'), { title: 'lunch', amount: 50 });
    await setDoc(doc(db, 'guests/G-1/settings/preferences'), { values: {} });
  });
}

describe('signed-out clients (SEC-AUTHZ-01)', () => {
  test('cannot read, list or write any guest data', async () => {
    await seedOwnedGuest();
    const db = anon();
    await assertFails(getDoc(doc(db, 'guests/G-1')));
    await assertFails(getDocs(collection(db, 'guests')));
    await assertFails(getDocs(collection(db, 'guests/G-1/transactions')));
    await assertFails(setDoc(doc(db, 'guests/G-2'), { owners: ['x'] }));
  });

  test('cannot touch meta or the old top-level transactions', async () => {
    await seed(async (db) => {
      await setDoc(doc(db, 'meta/a'), { x: 1 });
      await setDoc(doc(db, 'transactions/old'), { amount: 1 });
    });
    for (const db of [anon(), as('mallory')]) {
      await assertFails(getDoc(doc(db, 'meta/a')));
      await assertFails(setDoc(doc(db, 'meta/b'), { x: 1 }));
      await assertFails(getDoc(doc(db, 'transactions/old')));
      await assertFails(getDocs(collection(db, 'transactions')));
    }
  });
});

describe('guest workspaces (SEC-AUTHZ-02 IDOR/BOLA)', () => {
  test('nobody can list the guests collection', async () => {
    await seedOwnedGuest();
    await assertFails(getDocs(collection(as('alice'), 'guests')));
    await assertFails(getDocs(collection(as('mallory'), 'guests')));
  });

  test('the owner can read and write their own data', async () => {
    await seedOwnedGuest();
    const db = as('alice');
    await assertSucceeds(getDoc(doc(db, 'guests/G-1')));
    await assertSucceeds(getDocs(collection(db, 'guests/G-1/transactions')));
    await assertSucceeds(setDoc(doc(db, 'guests/G-1/transactions/t2'), { title: 'bus', amount: 15 }));
    await assertSucceeds(updateDoc(doc(db, 'guests/G-1'), { username: 'Alice B' }));
    await assertSucceeds(getDoc(doc(db, 'guests/G-1/settings/preferences')));
  });

  test('someone who knows the Guest ID but is not an owner gets nothing', async () => {
    await seedOwnedGuest();
    const db = as('mallory');
    await assertFails(getDoc(doc(db, 'guests/G-1')));
    await assertFails(getDocs(collection(db, 'guests/G-1/transactions')));
    await assertFails(getDoc(doc(db, 'guests/G-1/transactions/t1')));
    await assertFails(setDoc(doc(db, 'guests/G-1/transactions/x'), { amount: 1 }));
    await assertFails(deleteDoc(doc(db, 'guests/G-1/transactions/t1')));
    await assertFails(getDoc(doc(db, 'guests/G-1/settings/preferences')));
    await assertFails(deleteDoc(doc(db, 'guests/G-1')));
  });

  test('a non-owner cannot make themselves owner (privilege escalation)', async () => {
    await seedOwnedGuest();
    const db = as('mallory');
    await assertFails(updateDoc(doc(db, 'guests/G-1'), { owners: arrayUnion('mallory') }));
    await assertFails(updateDoc(doc(db, 'guests/G-1'), { owners: ['mallory'] }));
    await assertFails(
      updateDoc(doc(db, 'guests/G-1'), { owners: arrayUnion('mallory'), joinKey: 'z'.repeat(32) }),
    );
  });

  test('a device with the recovery key can join, and only add itself', async () => {
    await seedOwnedGuest();
    const db = as('phone2');
    await assertFails(
      updateDoc(doc(db, 'guests/G-1'), { owners: ['alice', 'phone2', 'mallory'], joinKey: KEY }),
    );
    await assertFails(updateDoc(doc(db, 'guests/G-1'), { owners: ['phone2'], joinKey: KEY }));
    await assertSucceeds(updateDoc(doc(db, 'guests/G-1'), { owners: arrayUnion('phone2'), joinKey: KEY }));
    await assertSucceeds(getDocs(collection(db, 'guests/G-1/transactions')));
  });

  test('recovery keys cannot be read back or created by non-owners', async () => {
    await seedOwnedGuest();
    await assertFails(getDoc(doc(as('mallory'), `guests/G-1/keys/${KEY}`)));
    await assertFails(getDocs(collection(as('mallory'), 'guests/G-1/keys')));
    await assertFails(getDoc(doc(as('alice'), `guests/G-1/keys/${KEY}`)));
    await assertFails(setDoc(doc(as('mallory'), `guests/G-1/keys/${'m'.repeat(32)}`), { createdAt: 1 }));
    await assertFails(setDoc(doc(as('alice'), 'guests/G-1/keys/short'), { createdAt: 1 }));
    await assertSucceeds(setDoc(doc(as('alice'), `guests/G-1/keys/${'a'.repeat(32)}`), { createdAt: 1 }));
  });

  test('a new guest must list its creator as the only owner', async () => {
    await assertFails(setDoc(doc(as('bob'), 'guests/G-new'), { username: 'Bob', owners: ['bob', 'eve'] }));
    await assertFails(setDoc(doc(as('bob'), 'guests/G-new'), { username: 'Bob', owners: ['eve'] }));
    await assertFails(setDoc(doc(as('bob'), 'guests/G-new'), { username: 'Bob' }));
    await assertSucceeds(getDoc(doc(as('bob'), 'guests/G-new'))); // not there yet: allowed
    await assertSucceeds(setDoc(doc(as('bob'), 'guests/G-new'), { username: 'Bob', owners: ['bob'] }));
  });

  test('a guest made before owners existed is claimed once, then locked', async () => {
    await seed(async (db) => {
      await setDoc(doc(db, 'guests/G-old'), { username: 'Old' });
      await setDoc(doc(db, 'guests/G-old/transactions/t1'), { amount: 1 });
    });
    // Before the claim the data itself stays closed to everyone.
    await assertFails(getDocs(collection(as('first'), 'guests/G-old/transactions')));
    await assertSucceeds(getDoc(doc(as('first'), 'guests/G-old')));
    await assertFails(updateDoc(doc(as('first'), 'guests/G-old'), { owners: ['first', 'second'] }));
    await assertFails(updateDoc(doc(as('first'), 'guests/G-old'), { owners: ['first'], username: 'X' }));
    await assertSucceeds(updateDoc(doc(as('first'), 'guests/G-old'), { owners: ['first'] }));
    await assertSucceeds(getDocs(collection(as('first'), 'guests/G-old/transactions')));
    await assertFails(updateDoc(doc(as('second'), 'guests/G-old'), { owners: ['second'] }));
    await assertFails(getDoc(doc(as('second'), 'guests/G-old')));
  });

  test('only an owner can delete the workspace', async () => {
    await seedOwnedGuest();
    await assertFails(deleteDoc(doc(as('mallory'), 'guests/G-1')));
    await assertSucceeds(deleteDoc(doc(as('alice'), 'guests/G-1/transactions/t1')));
    await assertSucceeds(deleteDoc(doc(as('alice'), 'guests/G-1')));
  });
});

describe('input validation (SEC-API-01 mass assignment / abuse)', () => {
  test('transactions must have sane types and sizes', async () => {
    await seedOwnedGuest();
    const db = as('alice');
    await assertFails(setDoc(doc(db, 'guests/G-1/transactions/a'), { amount: '100' }));
    await assertFails(setDoc(doc(db, 'guests/G-1/transactions/b'), { title: 'x'.repeat(501) }));
    const many = Object.fromEntries(Array.from({ length: 41 }, (_, i) => [`f${i}`, i]));
    await assertFails(setDoc(doc(db, 'guests/G-1/transactions/c'), many));
    await assertSucceeds(setDoc(doc(db, 'guests/G-1/transactions/d'), { title: 'ok', amount: 1 }));
  });

  test('a guest document only takes known fields', async () => {
    await seedOwnedGuest();
    await assertFails(updateDoc(doc(as('alice'), 'guests/G-1'), { isAdmin: true }));
    await assertFails(updateDoc(doc(as('alice'), 'guests/G-1'), { username: 'x'.repeat(101) }));
    await assertFails(updateDoc(doc(as('alice'), 'guests/G-1'), { owners: [] }));
  });

  test('unknown subcollections under a guest are refused', async () => {
    await seedOwnedGuest();
    await assertFails(setDoc(doc(as('alice'), 'guests/G-1/files/a'), { x: 1 }));
  });
});

describe('member accounts (SEC-AUTHZ-03)', () => {
  test('only the account itself reaches users/{uid}', async () => {
    await seed((db) => setDoc(doc(db, 'users/u1/transactions/t'), { amount: 1 }));
    await assertSucceeds(getDocs(collection(as('u1'), 'users/u1/transactions')));
    await assertFails(getDocs(collection(as('u2'), 'users/u1/transactions')));
    await assertFails(getDocs(collection(anon(), 'users/u1/transactions')));
    await assertFails(getDocs(collection(as('u1'), 'users')));
  });
});
