# Security acceptance criteria

A release that touches data access is ready when all of these hold. Each
needs evidence (a test run, a screenshot or a command output), not a belief.

## Must pass

1. `npm test` in `tool/firestore_rules_test`: all tests pass.
2. `flutter analyze`: no issues. `flutter test`: all pass.
3. Every security fix has a regression test that fails on the old code.
4. No secret in git: `git ls-files` shows no `google-services.json`,
   `firebase_options.dart`, keystore, `key.properties` or `.env`.
5. `android:allowBackup="false"` in the main manifest; no cleartext traffic
   outside the debug build.
6. Rules deployed only after the rollout steps in
   [ROLLOUT_PLAN.md](ROLLOUT_PLAN.md), and a signed-out production read
   returns `PERMISSION_DENIED` afterwards.
7. A rollback path is written down and the previous rules file is known.

## Should pass (not yet)

- App Check enforced for Firestore.
- Firestore point-in-time recovery or daily export enabled.
- Dependabot alerts reviewed in the last 30 days.
