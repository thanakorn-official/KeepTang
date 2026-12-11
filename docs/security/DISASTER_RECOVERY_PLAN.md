# Disaster recovery plan

## What can be lost

| Data | Copies today | Recovery |
| --- | --- | --- |
| Firestore data | Firestore (Google-managed, multi-zone) + each phone's offline cache | No point-in-time recovery or export is known to be on (KT-006). Partial: a phone that has not synced yet still holds its cache. |
| Balance-fill entries | Derived | The app recomputes them from transactions and typed balances on start |
| Typed balances, settings on the phone | SharedPreferences only | Lost with the phone (backup is off on purpose) |
| Release signing key | GitHub secrets + the maintainer's machine | Keep an offline copy; a lost key means users must reinstall |
| Firestore rules | Git (`firestore.rules`) | `git show <commit>:firestore.rules` then deploy |

## Rolling back the rules

```
# Only in an emergency, and knowing it reopens KT-001.
git show 3bf7846:firestore.rules > firestore.rules   # the last open version
firebase deploy --only firestore:rules
git checkout firestore.rules                          # back to the safe file
```

Prefer rolling forward with a fix. Rolling back reopens all guest data.

## To do (OPEN)

1. Turn on Firestore point-in-time recovery (7-day window).
2. Schedule a daily managed export to a Cloud Storage bucket with a
   lifecycle rule.
3. Test a restore into a scratch project once and record the time it took.
