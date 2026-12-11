# Security test report

Run on 2026-12-11 on a Windows developer machine. Nothing in this report was
run against the production database except where it says "production,
read only".

## 1. Firestore rules (Firestore Emulator)

```
cd tool/firestore_rules_test
npm ci
npm test        # needs Java 11+ on PATH
```

The suite loads `firestore.rules` (or `RULES_FILE`) into the emulator under
the throwaway project id `demo-keeptang`.

| Test ID | Test | New rules | Old rules (3bf7846) |
| --- | --- | --- | --- |
| SEC-AUTHZ-01 | Signed-out clients cannot read, list or write any guest data | PASS | FAIL |
| SEC-AUTHZ-01 | Signed-out clients cannot touch `meta` or top-level `transactions` | PASS | FAIL |
| SEC-AUTHZ-02 | Nobody can list the `guests` collection | PASS | FAIL |
| SEC-AUTHZ-02 | The owner can read and write their own data | PASS | PASS |
| SEC-AUTHZ-02 | Knowing the Guest ID without being an owner gives nothing | PASS | FAIL |
| SEC-AUTHZ-02 | A non-owner cannot make themselves owner | PASS | FAIL |
| SEC-AUTHZ-02 | A device with the recovery key can join, and only add itself | PASS | FAIL |
| SEC-AUTHZ-02 | Recovery keys cannot be read back or created by non-owners | PASS | FAIL |
| SEC-AUTHZ-02 | A new guest must list its creator as the only owner | PASS | FAIL |
| SEC-AUTHZ-02 | An old guest is claimed once, then locked | PASS | FAIL |
| SEC-AUTHZ-02 | Only an owner can delete the workspace | PASS | FAIL |
| SEC-API-01 | Transactions must have sane types and sizes | PASS | FAIL |
| SEC-API-01 | A guest document only takes known fields | PASS | FAIL |
| SEC-API-01 | Unknown subcollections under a guest are refused | PASS | FAIL |
| SEC-AUTHZ-03 | Only the account itself reaches `users/{uid}` | PASS | PASS |
| | **Total** | **15/15** | **2/15** |

`PERMISSION_DENIED` lines printed during the run are the expected refusals.

## 2. App unit tests

`flutter test`: **340 passed, 0 failed**. New for this review, group
"recovery code (SEC-AUTH-GUEST)" in `test/guest_service_test.dart`
(5 tests): splitting `guestId:key`, a bare Guest ID has no key, a short or
non-hex tail is not taken as a key, the saved key comes back with the
session, and signing out forgets the key.

`flutter analyze`: no issues.

## 3. End to end on an Android emulator (local Firebase emulators)

Debug build with `--dart-define=FIREBASE_EMULATOR_HOST=10.0.2.2`, against
the local Auth and Firestore emulators.

| Check | Result |
| --- | --- |
| Anonymous sign-in on start | PASS (after adding the Auth emulator to `firebase.json`; it failed before) |
| Existing guest is claimed: `owners` has 1 uid, `keys` collection created | PASS |
| No `PERMISSION_DENIED` during normal use | PASS |
| Join from a second device with the recovery code | **NOT VERIFIED** on a device (covered by rules tests only) |

This run caused incident INC-2026-12-11 (see
[INCIDENT_RESPONSE_PLAN.md](INCIDENT_RESPONSE_PLAN.md)) and finding KT-008.

## 4. Production, read only

A signed-out REST read of one guest's transactions succeeded on 2026-12-11.
That confirms KT-001 is live in production until the new rules are deployed.
No write was made by this check.

## Not tested

- App Check, MFA, email verification: not in place.
- `adb backup` with `allowBackup=false`: not run.
- Load or abuse testing: not run (and not to be run against production).
- The CI workflow `.github/workflows/security-tests.yml` has not run on
  GitHub yet.
