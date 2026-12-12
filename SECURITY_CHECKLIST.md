# Security checklist

Status on 2026-12-11. Details: [docs/security](docs/security/README.md).
Untested items are never counted as passed.

## Access control
- [x] Default-deny Firestore rules, owner-only data: **PASS** in emulator (15/15) and on GitHub CI. Deployed 2026-12-11.
- [x] No listing of other users' workspaces: **PASS** in emulator; production returns 403.
- [x] Guest workspaces need ownership or the recovery key: **PASS** in emulator. Deployed.
- [x] Old rules shown to be open (13/15 tests fail on them): **PASS** (evidence of KT-001).
- [x] New rules deployed to production and checked with a signed-out read: **PASS** (2026-12-11: guest doc, transactions, guests list and meta all return 403).
- [x] Anonymous sign-in provider enabled: **PASS** (Firebase console, 2026-12-11).

## Input
- [x] Type and size checks on transactions, guest docs, settings: **PASS** in emulator.

## Authentication
- [x] Passwords handled only by Firebase Auth: **PASS** (code review).
- [ ] Email verification: **NOT DONE**.
- [ ] MFA: **NOT DONE**.

## Device
- [x] `allowBackup=false`: **PASS** (manifest). On-device `adb backup` check: **NOT VERIFIED**.
- [x] Cleartext only in debug, only to emulator hosts: **PASS** (config review).
- [x] Slip images not uploaded: **PASS** (code review).

## Platform
- [ ] App Check: set up, **monitoring only, not enforced** (2026-12-12); Play Integrity on a real phone **NOT VERIFIED**.
- [ ] Firestore PITR or daily export: **NOT DONE**.
- [ ] Monitoring and alerts: **NOT DONE**.

## Supply chain
- [x] No secrets tracked in git: **PASS** (`.gitignore` and `git ls-files`).
- [x] Dependabot configured: **PASS** (file added; first run **NOT VERIFIED**).
- [x] Rules tests in CI: **PASS** (Security tests run on cb2f2fd).
- [x] Dev tooling vulnerabilities reviewed: **ACCEPTED** (KT-009).

## Process
- [x] Every security fix has a regression test: **PASS** (rules tests, recovery-code tests).
- [x] Rollback written down: **PASS** ([ROLLOUT_PLAN.md](docs/security/ROLLOUT_PLAN.md)).
- [x] Incident logged: INC-2026-12-11, recovery **pending owner's choice**.
