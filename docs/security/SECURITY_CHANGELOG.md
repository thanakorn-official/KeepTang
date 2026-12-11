# Security changelog

## Unreleased (2026-12-11)

### Fixed in code, waiting for deploy
- Firestore rules rewritten: default deny, owner-only guest workspaces,
  no listing of `guests`, `meta` and top-level `transactions` closed, type
  and size checks on writes (KT-001, KT-004).
- Guest workspaces now belong to their devices: anonymous sign-in, an
  `owners` list, and a 128-bit recovery key that the database never returns
  (KT-002). The "Guest ID" in the app became a "recovery code" with a
  warning not to share it.

### Fixed, ships with the next APK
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
