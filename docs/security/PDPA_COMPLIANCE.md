# PDPA notes (Thailand Personal Data Protection Act B.E. 2562)

This is a self-assessment by the developer, not legal advice and not a
certification.

| Topic | Today | Gap |
| --- | --- | --- |
| Personal data held | Email (members), financial transactions, slip reference numbers, typed balances | — |
| Sensitive data (s.26) | None collected | — |
| Purpose | Personal bookkeeping for the user themselves | Privacy page in Settings (what is kept, where, how long, the user's rights); its claims are checked by `test/data_export_test.dart` (**FIXED (not released)**) |
| Minimisation | Slip images stay on the phone; only the fields the user saves are synced | — |
| Security (s.37(1)) | Owner-only rules, TLS, Google encryption at rest, no app backup | No App Check |
| Erasure (s.33) | "Delete account" removes a member's data and account, or a guest's workspace and keys | Deleting a guest now also deletes this phone's anonymous sign-in (tested on an emulator against production: workspace 404, Auth lookup 0 users). Sign-ins of other phones that joined the same guest are not removed (**FIXED (not released)**, other phones **OPEN**) |
| Access / portability (s.30–31) | Data visible in the app; "Download my data" saves every entry (trash included) as CSV or JSON with settings, never the Guest ID or its key | (**FIXED (not released)**, tested on an emulator) |
| Processor | Google (Firebase); Firestore in `asia-southeast1` (Singapore), checked with `firebase firestore:databases:get` on 2026-12-11 | Google's DPA not reviewed here (**NOT VERIFIED**) |
| Breach notice (s.37(4)) | Plan in [INCIDENT_RESPONSE_PLAN.md](INCIDENT_RESPONSE_PLAN.md) | Contact channel for users is GitHub only |
| Retention | Kept until the user deletes it; trash entries over 30 days are removed when the trash is opened | No expiry while the trash is never opened |

## Exposure before this review

While KT-001 was live, guest workspaces could be read by anyone who called
Firestore directly. There is no access logging, so it is **unknown** whether
anyone did. If a guest's data is found to have been accessed, the plan's
breach steps apply.
