// Read-only aggregate counts for the KeepTang Firestore workspace model.
// No workspace IDs, transaction data, names, or email addresses are printed.
//
//   node tool/user_count/user_count.mjs --backup FILE.json
//   node tool/user_count/user_count.mjs --backup FILE.ktbk --key PRIVATE.pem
//   GOOGLE_OAUTH_ACCESS_TOKEN=... node tool/user_count/user_count.mjs \
//     --production --project expense-tracker-b6ec8

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import { decrypt, exportAll, firestoreClient } from '../firestore_backup/backup.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));

/** Read a Firestore REST value or the app's ISO date string. */
export function transactionDate(fields) {
  const raw = fields?.date;
  const value = raw && typeof raw === 'object'
    ? raw.timestampValue ?? raw.stringValue
    : raw;
  if (typeof value !== 'string') return null;
  const date = new Date(value);
  return Number.isNaN(date.getTime()) ? null : date;
}

/**
 * Aggregate workspace and recent-activity counts from backup.mjs document
 * records. A workspace is active in a window if any of its transactions has
 * a valid date in that rolling window.
 */
export function countWorkspaces(documents, { now = new Date() } = {}) {
  const workspaces = { guests: new Map(), users: new Map() };
  for (const document of documents) {
    const match = /^(guests|users)\/([^/]+)(?:\/transactions\/([^/]+))?$/.exec(document.path);
    if (!match) continue;
    const [, kind, id, transactionId] = match;
    if (!workspaces[kind].has(id)) workspaces[kind].set(id, { dates: [] });
    if (transactionId) {
      const date = transactionDate(document.fields);
      if (date) workspaces[kind].get(id).dates.push(date);
    }
  }

  const counts = {};
  for (const [kind, records] of Object.entries(workspaces)) {
    counts[kind] = {
      total: records.size,
      active7Days: 0,
      active30Days: 0,
    };
    for (const { dates } of records.values()) {
      if (dates.some((date) => date <= now && date > new Date(now.getTime() - 7 * 86400000))) {
        counts[kind].active7Days++;
      }
      if (dates.some((date) => date <= now && date > new Date(now.getTime() - 30 * 86400000))) {
        counts[kind].active30Days++;
      }
    }
  }
  return counts;
}

function parseArgs(argv) {
  const out = {};
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (!arg.startsWith('--')) continue;
    const next = argv[i + 1];
    if (next === undefined || next.startsWith('--')) out[arg.slice(2)] = true;
    else out[arg.slice(2)] = argv[++i];
  }
  return out;
}

async function loadBackup(file, keyFile) {
  const bytes = fs.readFileSync(file);
  const plain = file.toLowerCase().endsWith('.ktbk')
    ? decrypt(bytes, fs.readFileSync(keyFile, 'utf8'))
    : bytes;
  const backup = JSON.parse(plain.toString('utf8'));
  if (backup.format !== 1 || !Array.isArray(backup.documents)) {
    throw new Error('Backup must use KeepTang format 1.');
  }
  return backup.documents;
}

function printCounts(label, counts) {
  console.log(`${label}`);
  console.log(`  Guest workspaces: ${counts.guests.total}`);
  console.log(`  Member workspaces: ${counts.users.total}`);
  console.log(`  Guests active in 7 days: ${counts.guests.active7Days}`);
  console.log(`  Members active in 7 days: ${counts.users.active7Days}`);
  console.log(`  Guests active in 30 days: ${counts.guests.active30Days}`);
  console.log(`  Members active in 30 days: ${counts.users.active30Days}`);
}

export async function main(argv) {
  const opts = parseArgs(argv);
  let ran = false;
  if (opts.backup) {
    if (opts.backup.toLowerCase().endsWith('.ktbk') && !opts.key) {
      throw new Error('--key is required when reading an encrypted .ktbk backup.');
    }
    const docs = await loadBackup(opts.backup, opts.key);
    printCounts('Decrypted backup', countWorkspaces(docs));
    ran = true;
  }
  if (opts.production) {
    if (!process.env.GOOGLE_OAUTH_ACCESS_TOKEN) {
      throw new Error('Set GOOGLE_OAUTH_ACCESS_TOKEN for read-only production access.');
    }
    if (!opts.project || opts.project === true) throw new Error('--project is required.');
    const client = firestoreClient({
      project: opts.project,
      token: process.env.GOOGLE_OAUTH_ACCESS_TOKEN,
    });
    const docs = await exportAll(client);
    printCounts('Production Firestore', countWorkspaces(docs));
    ran = true;
  }
  if (!ran) {
    throw new Error(
      'Use --backup FILE.json [--key PRIVATE.pem] and/or --production --project ID.',
    );
  }
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  main(process.argv.slice(2)).catch((error) => {
    // Errors from backup.mjs and the Firestore REST wrapper contain no records.
    console.error(error.message);
    process.exitCode = 1;
  });
}
