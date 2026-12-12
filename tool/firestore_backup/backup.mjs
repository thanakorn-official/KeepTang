// Daily Firestore backup for KeepTang, encrypted so that only the holder of
// the private key can read it. Run by .github/workflows/backup.yml; how to
// restore: docs/BACKUP.md.
//
// Only Node's own modules: nothing to install, nothing third-party touches
// the data.
//
//   node backup.mjs export  --project ID --out FILE.ktbk [--pubkey FILE]
//   node backup.mjs decrypt --in FILE.ktbk --key PRIVATE.pem --out FILE.json
//   node backup.mjs restore --in FILE.json --project ID
//                           [--yes-overwrite-production]
//
// export/restore read the access token from GOOGLE_OAUTH_ACCESS_TOKEN, or talk
// to the emulator when FIRESTORE_EMULATOR_HOST is set.

import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
export const DEFAULT_PUBKEY = path.join(here, 'backup_public_key.pem');

// ---------------------------------------------------------------- reading

/** Talks to Firestore's REST API (or the emulator). */
export function firestoreClient({ project, token, emulatorHost, fetchFn = fetch }) {
  const root = emulatorHost
    ? `http://${emulatorHost}/v1`
    : 'https://firestore.googleapis.com/v1';
  const docs = `projects/${project}/databases/(default)/documents`;
  const headers = {
    'Content-Type': 'application/json',
    Authorization: `Bearer ${emulatorHost ? 'owner' : token}`,
  };
  async function call(method, url, body) {
    const r = await fetchFn(url, {
      method,
      headers,
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    if (!r.ok) {
      // The body may echo document data: keep only the status.
      throw new Error(`Firestore ${method} answered ${r.status}`);
    }
    return r.json();
  }
  return {
    docs,
    /** Collection ids directly under [parent] ('' = the database root). */
    async collectionIds(parent) {
      const out = [];
      let pageToken;
      do {
        const j = await call(
          'POST',
          `${root}/${docs}${parent ? '/' + parent : ''}:listCollectionIds`,
          { pageSize: 300, ...(pageToken ? { pageToken } : {}) },
        );
        out.push(...(j.collectionIds ?? []));
        pageToken = j.nextPageToken;
      } while (pageToken);
      return out;
    },
    /** Documents in a collection, including "missing" ones that exist only
     * as parents of subcollections (as users/{uid} does). */
    async documents(collectionPath) {
      const out = [];
      let pageToken = '';
      do {
        const q = new URLSearchParams({ pageSize: '300', showMissing: 'true' });
        if (pageToken) q.set('pageToken', pageToken);
        const j = await call('GET', `${root}/${docs}/${collectionPath}?${q}`);
        out.push(...(j.documents ?? []));
        pageToken = j.nextPageToken;
      } while (pageToken);
      return out;
    },
    async commit(writes) {
      return call('POST', `${root}/${docs}:commit`, { writes });
    },
  };
}

/** Every document in the database, depth first, as
 * `{ path: 'guests/G-x/keys/k', fields: {...REST typed values...} | null }`.
 * `fields: null` marks a document that only holds subcollections. */
export async function exportAll(client) {
  const out = [];
  async function walk(parent) {
    for (const id of await client.collectionIds(parent)) {
      const collection = parent ? `${parent}/${id}` : id;
      for (const d of await client.documents(collection)) {
        const docPath = d.name.slice(d.name.indexOf(client.docs) + client.docs.length + 1);
        out.push({ path: docPath, fields: d.createTime ? d.fields ?? {} : null });
        await walk(docPath);
      }
    }
  }
  await walk('');
  out.sort((a, b) => (a.path < b.path ? -1 : a.path > b.path ? 1 : 0));
  return out;
}

// ------------------------------------------------------------- encryption
//
// File layout (version 1):
//   "KTBK1"  | u16 wrapped-key length | wrapped key (RSA-OAEP-SHA256)
//   | 12-byte IV | 16-byte GCM tag | AES-256-GCM(gzip(json))
// A changed byte anywhere fails decryption instead of giving wrong data.

const MAGIC = Buffer.from('KTBK1');

export function encrypt(plain, publicKeyPem) {
  const key = crypto.randomBytes(32);
  const iv = crypto.randomBytes(12);
  const cipher = crypto.createCipheriv('aes-256-gcm', key, iv);
  cipher.setAAD(MAGIC);
  const body = Buffer.concat([cipher.update(zlib.gzipSync(plain)), cipher.final()]);
  const wrapped = crypto.publicEncrypt(
    { key: publicKeyPem, padding: crypto.constants.RSA_PKCS1_OAEP_PADDING, oaepHash: 'sha256' },
    key,
  );
  const len = Buffer.alloc(2);
  len.writeUInt16BE(wrapped.length);
  return Buffer.concat([MAGIC, len, wrapped, iv, cipher.getAuthTag(), body]);
}

export function decrypt(file, privateKeyPem) {
  if (!file.subarray(0, MAGIC.length).equals(MAGIC)) {
    throw new Error('Not a KeepTang backup (KTBK1)');
  }
  let at = MAGIC.length;
  const len = file.readUInt16BE(at);
  at += 2;
  const wrapped = file.subarray(at, at + len);
  at += len;
  const iv = file.subarray(at, at + 12);
  const tag = file.subarray(at + 12, at + 28);
  const body = file.subarray(at + 28);
  const key = crypto.privateDecrypt(
    { key: privateKeyPem, padding: crypto.constants.RSA_PKCS1_OAEP_PADDING, oaepHash: 'sha256' },
    wrapped,
  );
  const decipher = crypto.createDecipheriv('aes-256-gcm', key, iv);
  decipher.setAAD(MAGIC);
  decipher.setAuthTag(tag);
  return zlib.gunzipSync(Buffer.concat([decipher.update(body), decipher.final()]));
}

/** What a backup holds, as JSON text (format 1). */
export function serialize(project, documents, now = new Date()) {
  return JSON.stringify({ format: 1, project, takenAt: now.toISOString(), documents });
}

// ---------------------------------------------------------------- restore

/** Writes every document back (overwriting what is there; nothing else is
 * deleted), at most 400 per commit. Returns how many were written. */
export async function restoreAll(client, documents) {
  const writes = documents
    .filter((d) => d.fields !== null)
    .map((d) => ({ update: { name: `${client.docs}/${d.path}`, fields: d.fields } }));
  for (let i = 0; i < writes.length; i += 400) {
    await client.commit(writes.slice(i, i + 400));
  }
  return writes.length;
}

// -------------------------------------------------------------------- CLI

function args(argv) {
  const out = {};
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (!a.startsWith('--')) continue;
    const next = argv[i + 1];
    if (next === undefined || next.startsWith('--')) out[a.slice(2)] = true;
    else out[a.slice(2)] = argv[++i];
  }
  return out;
}

function need(opts, name) {
  if (!opts[name] || opts[name] === true) throw new Error(`--${name} is required`);
  return opts[name];
}

function clientFrom(opts) {
  const emulatorHost = process.env.FIRESTORE_EMULATOR_HOST;
  const token = process.env.GOOGLE_OAUTH_ACCESS_TOKEN;
  if (!emulatorHost && !token) {
    throw new Error('Set GOOGLE_OAUTH_ACCESS_TOKEN (or FIRESTORE_EMULATOR_HOST)');
  }
  return firestoreClient({ project: need(opts, 'project'), token, emulatorHost });
}

export async function main(argv) {
  const [cmd, ...rest] = argv;
  const opts = args(rest);
  if (cmd === 'export') {
    const client = clientFrom(opts);
    const documents = await exportAll(client);
    const pub = fs.readFileSync(opts.pubkey || DEFAULT_PUBKEY, 'utf8');
    const file = encrypt(Buffer.from(serialize(opts.project, documents)), pub);
    fs.writeFileSync(need(opts, 'out'), file);
    // Counts only: the log of a public repository is public.
    console.log(`Backed up ${documents.length} documents (${file.length} bytes, encrypted).`);
    return;
  }
  if (cmd === 'decrypt') {
    const plain = decrypt(
      fs.readFileSync(need(opts, 'in')),
      fs.readFileSync(need(opts, 'key'), 'utf8'),
    );
    fs.writeFileSync(need(opts, 'out'), plain);
    const j = JSON.parse(plain);
    console.log(`${j.documents.length} documents from ${j.project}, taken ${j.takenAt}.`);
    return;
  }
  if (cmd === 'restore') {
    const project = need(opts, 'project');
    if (!process.env.FIRESTORE_EMULATOR_HOST && !opts['yes-overwrite-production']) {
      throw new Error(
        'Restoring into a real project overwrites its documents. Try it on the ' +
          'emulator first, then add --yes-overwrite-production.',
      );
    }
    const j = JSON.parse(fs.readFileSync(need(opts, 'in'), 'utf8'));
    if (j.format !== 1) throw new Error(`Unknown backup format ${j.format}`);
    const n = await restoreAll(clientFrom({ ...opts, project }), j.documents);
    console.log(`Restored ${n} documents into ${project}.`);
    return;
  }
  throw new Error('Use: export | decrypt | restore (see the top of backup.mjs)');
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  main(process.argv.slice(2)).catch((e) => {
    console.error(e.message);
    process.exit(1);
  });
}
