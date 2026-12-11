# Security policy

## Reporting a vulnerability

Please do not open a public issue. Use GitHub's private vulnerability
reporting on this repository (Security › Report a vulnerability). Include
what you found, how to reproduce it against the **local emulator**, and its
impact. Expect a first reply within 7 days.

Please do not test against the production Firebase project or other
people's data.

## Supported versions

Only the latest release gets fixes. The app updates itself from GitHub
Releases.

## Rules for changes

- Every security fix comes with a regression test that fails before the fix.
- Rules changes pass `tool/firestore_rules_test` before deploy, and are
  deployed only by the maintainer, after the rollout steps are met.
- Never commit `google-services.json`, `lib/firebase_options.dart`,
  keystores, `key.properties`, `.env` or service-account files.
- Never point a debug build at production while testing security; use
  `--dart-define=FIREBASE_EMULATOR_HOST=10.0.2.2` and a separate emulator
  image.
- Do not weaken a rule to make a feature work; change the feature.
