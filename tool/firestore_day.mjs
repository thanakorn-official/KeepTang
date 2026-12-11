// Lists one day's transactions of a workspace in Firestore (read only).
//
//   node tool/firestore_day.mjs <date> <workspace>
//
//   <date>       2026-12-08, or "today"
//   <workspace>  users/<uid>  or  guests/<guest id>
//
// Uses the login of the Firebase CLI (run `firebase login` first; any
// firebase command refreshes it). Nothing is written.
import fs from 'fs';
import os from 'os';

const project = 'expense-tracker-b6ec8';
const [dateArg = 'today', workspace] = process.argv.slice(2);
if (!workspace || !/^(users|guests)\/[^/]+$/.test(workspace)) {
  console.error('usage: node tool/firestore_day.mjs <date|today> <users/UID | guests/G-ID>');
  process.exit(1);
}
const pad = (n) => String(n).padStart(2, '0');
const now = new Date();
const day = dateArg === 'today'
  ? `${now.getFullYear()}-${pad(now.getMonth() + 1)}-${pad(now.getDate())}`
  : dateArg;
if (!/^\d{4}-\d{2}-\d{2}$/.test(day)) {
  console.error('date must look like 2026-12-08');
  process.exit(1);
}
const next = new Date(`${day}T00:00:00Z`);
next.setUTCDate(next.getUTCDate() + 1);
const nextDay = next.toISOString().slice(0, 10);

const cfg = JSON.parse(fs.readFileSync(
  `${os.homedir()}/.config/configstore/firebase-tools.json`, 'utf8'));
const token = cfg.tokens?.access_token;
if (!token) {
  console.error('not logged in: run `firebase login`');
  process.exit(1);
}

// Dates are stored as local ISO text ("2026-12-08T07:49:00.000"), so one
// day is the text range [day, next day).
const res = await fetch(
  `https://firestore.googleapis.com/v1/projects/${project}/databases/(default)/documents/${workspace}:runQuery`,
  {
    method: 'POST',
    headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      structuredQuery: {
        from: [{ collectionId: 'transactions' }],
        where: {
          compositeFilter: {
            op: 'AND',
            filters: [
              { fieldFilter: { field: { fieldPath: 'date' }, op: 'GREATER_THAN_OR_EQUAL', value: { stringValue: day } } },
              { fieldFilter: { field: { fieldPath: 'date' }, op: 'LESS_THAN', value: { stringValue: nextDay } } },
            ],
          },
        },
        orderBy: [{ field: { fieldPath: 'date' } }],
      },
    }),
  });
if (res.status === 401) {
  console.error('login expired: run any firebase command (e.g. `firebase projects:list`) and try again');
  process.exit(1);
}
if (!res.ok) {
  console.error(`Firestore said ${res.status}: ${await res.text()}`);
  process.exit(1);
}
const val = (v) => (v ? Object.values(v)[0] : undefined);
const rows = (await res.json()).filter((r) => r.document).map((r) => {
  const f = r.document.fields;
  const expense = val(f.isExpense) == 1 || val(f.isExpense) === true;
  return {
    time: String(val(f.date)).slice(11, 16),
    kind: f.transferId ? 'transfer' : expense ? 'expense' : 'income',
    amount: (expense ? -1 : 1) * Number(val(f.amount)),
    title: val(f.title),
    account: val(f.paymentMethod),
    category: val(f.category),
    deleted: f.deletedAt ? 'yes' : '',
    id: r.document.name.split('/').pop(),
  };
});
console.log(`${workspace} · ${day} · ${rows.length} entries`);
if (rows.length) console.table(rows);
const live = rows.filter((r) => !r.deleted);
console.log(`total (not deleted): ${live.reduce((s, r) => s + r.amount, 0).toFixed(2)}`);
