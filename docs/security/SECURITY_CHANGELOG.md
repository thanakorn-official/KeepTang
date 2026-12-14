# Security changelog

## Unreleased (branch feat/widget-options)

- Home-screen widget settings per widget: account, period (day, week, month or
  year), light or dark background and its opacity. The app now hands the
  widget each account's ring for all four periods; it is still cleared as
  before, and no new figure is stored.

## Unreleased (branch feat/donut-widget)

### Added
- Home-screen widget (2×2 ring, like the dashboard's circle):
  - when it is added it asks which account to show, from "all accounts"
    to "unspecified"; long-press it to change; tapping it opens that
    account;
  - the account picker only answers for this app's own widgets;
  - amounts show by default (the owner's choice, 2026-12-13); Settings
    can hide them as •••• for anyone who sees the home screen;
  - it is cleared on sign-out, on deleting data, and when the app opens
    with nobody signed in. A page still open while data is deleted can no
    longer put figures back (found on a Pixel 6);
  - "show amounts" goes back to the default on sign-out;
  - the widget never goes online and can only open the app.

## Backup (branch feat/backup), not in the app

### Added
- Daily encrypted Firestore backup by GitHub Actions, kept 90 days
  (docs/BACKUP.md, KT-006):
  - it signs in with Workload Identity (no keys) as a read-only service
    account;
  - the backup is encrypted on the runner with RSA-4096 + AES-256-GCM, and
    only the owner's private key opens it.

## v1.5.9 (branch feat/app-check)

### Added
- Firebase App Check (Play Integrity in release builds, the debug provider
  in debug builds), measuring only: nothing is enforced yet (KT-005).

### Fixed
- Releases are signed with a new KeepTang release key instead of the
  Android debug key; the workflow refuses any APK signed otherwise
  (KT-011). Installs of v1.5.8 or older must be uninstalled once.

## v1.5.8 (branch feat/privacy)

### Added
- Privacy page in Settings, every line checked against the code; a test
  fails when a claim stops matching (no trackers, slips not uploaded,
  30-day trash).
- "Download my data": CSV (cells a spreadsheet would run as a formula are
  defused) or full JSON, saved through Android's own "save as" screen, no
  storage permission; the Guest ID and recovery key are never written.

### Fixed
- Deleting a guest also deletes this phone's anonymous Firebase sign-in
  (PDPA erasure gap). Email accounts are never touched by this step.
- Dart packages updated (KT-010).

## v1.5.5 (2026-12-11)

### Fixed, rules deployed 2026-12-11
- Firestore rules rewritten: default deny, owner-only guest workspaces,
  no listing of `guests`, `meta` and top-level `transactions` closed, type
  and size checks on writes (KT-001, KT-004).
- Guest workspaces now belong to their devices: anonymous sign-in, an
  `owners` list, and a 128-bit recovery key that the database never returns
  (KT-002). The "Guest ID" in the app became a "recovery code" with a
  warning not to share it.

### Fixed in the APK
- `android:allowBackup="false"` (KT-003).
- Debug-only network config that allows plain HTTP to the local emulators
  only.
- Emulator mode no longer uses the Firestore offline cache (KT-008).

### Added
- Rules regression tests on the Firestore Emulator (15 tests) and a GitHub
  workflow that runs them on every rules change.
- Dependabot for pub, npm and GitHub Actions.
- These security documents and `SECURITY_CHECKLIST.md`.

### Incident
- INC-2026-12-11: a test run rewrote three of the developer's own
  balance-fill entries in production. See the incident log.
