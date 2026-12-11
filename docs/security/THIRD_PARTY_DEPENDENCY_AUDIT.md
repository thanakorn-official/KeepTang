# Third-party dependency audit

Taken 2026-12-11 with `flutter pub outdated` and `npm audit`. No CVE database
was checked for the Dart packages, so "no known issue" below means none was
looked up, not that none exists.

## Shipped in the app (Dart)

| Package | In use | Latest | Note |
| --- | --- | --- | --- |
| firebase_core | 5.2.x | — | current major |
| firebase_auth | 7.1.x | — | current major |
| cloud_firestore | 7.2.x | — | current major |
| shared_preferences | 2.5.x | — | |
| path_provider | 2.1.x | — | |
| image_picker | 1.2.x | — | |
| photo_manager | 3.12.x | — | reads the photo library (needs permission) |
| google_mlkit_text_recognition | 0.17.1 | 1.0.3 | behind a major version (KT-010) |
| fl_chart | 1.3.1 | 1.3.2 | patch behind |
| google_mlkit_barcode_scanning | 0.16.1 | — | reads the slip QR code on the phone; Android uses the Google Play services model (`play-services-mlkit-barcode-scanning`) |
| intl | 0.20.x | — | |
| cupertino_icons | 1.0.9 | 2.0.0 | icons only |

## Not shipped: rules test tooling (npm)

`npm audit` in `tool/firestore_rules_test`: **20 issues (6 high, 14
moderate)**, all from `firebase-tools`, the `firebase` JS SDK and
`@firebase/rules-unit-testing` through `tar`, `@grpc/grpc-js`, `glob`,
`minimatch`, `uuid` and others. These run only on a developer machine or CI
against a local emulator. Status: ACCEPTED (KT-009); revisit when Dependabot
offers fixed versions.

## Ongoing

`.github/dependabot.yml` checks pub, npm and GitHub Actions weekly.
