# Daily Firestore backup

Every day at 02:17 Thailand time, `.github/workflows/backup.yml` copies the
whole Firestore database (`expense-tracker-b6ec8`), encrypts it, and keeps it
as a workflow artifact for 90 days. It costs nothing: Firebase stays on the
free plan, and the daily read of about 1,400 documents is far below the free
50,000 reads a day.

## How it is protected

| Concern | How |
| --- | --- |
| A stolen key | There is no key. GitHub signs in through Workload Identity (pool `github`, provider `keeptang-backup`), which Google accepts only from `backup.yml` on `main` of this repository. |
| What the sign-in can do | Service account `firestore-backup@…` has one role, `roles/datastore.viewer`: read Firestore, nothing else. It has no keys. |
| Reading the artifact | The repository is public. The file is encrypted on the runner before upload (AES-256-GCM with a random key, wrapped with RSA-4096-OAEP). Only `keeptang-backup-private-key.pem` opens it. The public key is `tool/firestore_backup/backup_public_key.pem`. |
| Tampering | GCM checks every byte. A changed file fails to decrypt rather than giving wrong data. |
| The log | Counts only, never document contents. The workflow refuses to upload a file that does not start with `KTBK1`. |

**The private key** was created on the maintainer's PC at
`%USERPROFILE%\KeepTang-signing\keeptang-backup-private-key.pem`. Keep it in a
password manager. **Without it no backup can be opened**, and it cannot be made
again. With it, anyone holding a backup can read everyone's data.

## Restore

1. Download the artifact (Actions › Firestore backup › a run › Artifacts) and
   unzip it to get `keeptang-firestore-YYYY-MM-DD.ktbk`.
2. Decrypt it. This writes plain user data: keep it off shared folders and
   delete it afterwards.
   ```
   node tool/firestore_backup/backup.mjs decrypt --in keeptang-firestore-2026-12-13.ktbk --key %USERPROFILE%\KeepTang-signing\keeptang-backup-private-key.pem --out restore.json
   ```
3. Try it on the emulator first:
   ```
   firebase emulators:start --only firestore --project demo-restore
   set FIRESTORE_EMULATOR_HOST=127.0.0.1:8080
   node tool/firestore_backup/backup.mjs restore --in restore.json --project demo-restore
   ```
4. Restore into production only when sure. It **overwrites** the documents in
   the backup and leaves every other document alone (nothing is deleted):
   ```
   set GOOGLE_OAUTH_ACCESS_TOKEN=<a token of a project owner>
   node tool/firestore_backup/backup.mjs restore --in restore.json --project expense-tracker-b6ec8 --yes-overwrite-production
   ```
5. Delete `restore.json`.

## Tests

`node --test tool/firestore_backup/backup.test.mjs` checks:
- the round trip;
- that a changed byte or the wrong key is refused;
- that no private key sits in the folder;
- that every collection, subcollection and parent-only document is walked;
- that errors don't echo data;
- that restore needs `--yes-overwrite-production` for a real project.

With `FIRESTORE_EMULATOR_HOST` set, it also exports from the emulator, encrypts,
decrypts and restores into an empty project, and compares the two.

## Turning it off (rollback)

- Stop backups: disable the workflow in Actions, or delete `backup.yml`.
- Remove the access as well, in the Google Cloud console for the project:
  - IAM: remove `roles/datastore.viewer` from `firestore-backup@…`;
  - IAM › Service accounts: delete `firestore-backup`;
  - IAM › Workload Identity Federation: delete pool `github`.
- Old artifacts expire on their own after 90 days, or can be deleted from each
  run.
