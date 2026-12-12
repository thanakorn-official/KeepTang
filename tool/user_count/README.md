# KeepTang workspace counts

This tool reports only aggregate numbers. It counts guest workspaces under
`guests/{guestId}` and member workspaces under `users/{uid}`. A workspace is
active in a 7 or 30 day rolling window when at least one direct child document
in its `transactions` collection has a valid `date` inside that window. The
window end is the time the command runs; future-dated transactions do not count.

## Read a decrypted or encrypted backup

```powershell
node tool/user_count/user_count.mjs --backup C:\path\to\backup.json
```

For an encrypted `.ktbk` file, pass the private key file through `--key`. The
tool decrypts in memory and prints counts only; it does not create a plaintext
backup file:

```powershell
node tool/user_count/user_count.mjs --backup C:\path\to\backup.ktbk --key C:\path\to\backup_private_key.pem
```

The private key stays on the local machine. Never put it in the repository,
pass its contents as a command argument, or paste its contents into output.

## Read production Firestore

This path is read-only. First obtain an OAuth access token with an identity that
already has Firestore read permission, then pass it through the environment.
Do not grant new IAM permissions for this report. The tool uses Firestore REST
collection listing and document listing calls; it has no production write path.

```powershell
$env:GOOGLE_OAUTH_ACCESS_TOKEN = '<access token>'
node tool/user_count/user_count.mjs --production --project expense-tracker-b6ec8
Remove-Item Env:GOOGLE_OAUTH_ACCESS_TOKEN
```

For a backup and a production snapshot, supply both `--backup` and
`--production`; each source is reported separately so their dates are clear.
The command prints workspace totals and active workspace counts only. It never
prints workspace IDs, transaction fields, names, or email addresses.

## Tests

Run unit tests without an emulator:

```powershell
node --test tool/user_count/user_count.test.mjs
```

The emulator integration test requires `FIRESTORE_EMULATOR_HOST` to point at a
local Firestore emulator and writes only synthetic data to the demo project
`demo-keeptang-user-count`. It does not connect to the production project.

For the comparison requested on 2026-12-12, expected totals are approximately
4 guest workspaces and 1 member workspace. Treat that as a sanity check, not a
test result; compare it with an actual count from the specified source.
