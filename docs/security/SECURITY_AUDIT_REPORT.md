# Security audit report

- **Scope:** the KeepTang Android app (Flutter), `firestore.rules`, Firebase
  configuration in this repository, the release workflow.
- **Out of scope:** Firebase/Google infrastructure, the Firebase console
  settings (seen only through screenshots), iOS/desktop builds (not released).
- **Date:** 2026-12-11. Reviewer: internal (developer with an AI assistant).
- **Method:** code reading, Firestore Emulator tests, a read-only check of the
  production rules' behaviour, Android manifest review, dependency listing.
  No attack was run against production or any third party.

## Summary

KeepTang has no server of its own. The app talks straight to Cloud Firestore,
so `firestore.rules` is the only access control. Before this review those
rules let **anyone on the internet**, signed in or not, list every guest
workspace and read or change its transactions. That is the main finding.

| ID | Finding | Severity | Status |
| --- | --- | --- | --- |
| KT-001 | Firestore rules open to everyone for guest data, `meta` and top-level `transactions` | Critical | FIXED (deployed 2026-12-11) |
| KT-002 | Guest ID worked as the only password; older IDs were the username | High | FIXED (deployed 2026-12-11) |
| KT-003 | Android backup copied app data (prefs, cache) off the phone | Medium | FIXED (released in v1.5.5) |
| KT-004 | No type or size checks on written documents | Medium | FIXED (deployed 2026-12-11) |
| KT-005 | No Firebase App Check | Medium | OPEN (monitoring, not enforced) |
| KT-011 | Release APKs signed with the Android debug key | High | FIXED (not released) |
| KT-006 | No point-in-time recovery or scheduled export | Medium | FIX IN PLACE (daily encrypted backup) / NOT VERIFIED ON GITHUB |
| KT-007 | No email verification or MFA for email accounts | Low | OPEN |
| KT-008 | Emulator test runs share the device's offline cache with production | High (process) | FIXED; caused INC-2026-12-11 |
| KT-009 | Known vulnerabilities in rules-test tooling (dev only) | Low | ACCEPTED |
| KT-010 | Several Dart packages behind latest | Low | FIXED (not released) |

Details and evidence: [VULNERABILITY_REGISTER.md](VULNERABILITY_REGISTER.md).

## Evidence that KT-001 was real

The same 15-test suite run against the rules that were live before this
review (`git show 3bf7846:firestore.rules`): **13 failed, 2 passed**. The
failures include "signed-out clients cannot read, list or write any guest
data" and "nobody can list the guests collection". Against the new rules:
**15 passed**. See [SECURITY_TEST_REPORT.md](SECURITY_TEST_REPORT.md).

## What still has to happen

1. Turn on the Anonymous sign-in provider in the Firebase console.
2. Ship the app version that claims ownership, and open it on every device
   that shares a guest, while the old rules are still live.
3. Deploy the new rules (`firebase deploy --only firestore:rules`).
4. Re-run the production read check and expect `PERMISSION_DENIED`.

All four steps were done on 2026-12-11 (app v1.5.5; signed-out reads now return 403).
The order and the rollback are in [ROLLOUT_PLAN.md](ROLLOUT_PLAN.md).
