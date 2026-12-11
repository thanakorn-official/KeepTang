# PDPA notes (Thailand Personal Data Protection Act B.E. 2562)

This is a self-assessment by the developer, not legal advice and not a
certification.

| Topic | Today | Gap |
| --- | --- | --- |
| Personal data held | Email (members), financial transactions, slip reference numbers, typed balances | — |
| Sensitive data (s.26) | None collected | — |
| Purpose | Personal bookkeeping for the user themselves | No written privacy notice in the app (**OPEN**) |
| Minimisation | Slip images stay on the phone; only the fields the user saves are synced | — |
| Security (s.37(1)) | Owner-only rules, TLS, Google encryption at rest, no app backup | Rules not deployed yet (KT-001); no App Check |
| Erasure (s.33) | "Delete account" removes a member's data and account, or a guest's workspace and keys | Anonymous Auth users left behind after a guest is deleted are not removed (**OPEN**) |
| Access / portability (s.30–31) | Data visible in the app | No export button (**OPEN**) |
| Processor | Google (Firebase) | Data region and Google's DPA not reviewed here (**NOT VERIFIED**) |
| Breach notice (s.37(4)) | Plan in [INCIDENT_RESPONSE_PLAN.md](INCIDENT_RESPONSE_PLAN.md) | Contact channel for users is GitHub only |
| Retention | Kept until the user deletes it; deleted items sit in an in-app trash | No automatic expiry |

## Exposure before this review

While KT-001 was live, guest workspaces could be read by anyone who called
Firestore directly. There is no access logging, so it is **unknown** whether
anyone did. If a guest's data is found to have been accessed, the plan's
breach steps apply.
