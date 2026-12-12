# Disaster recovery plan

## What can be lost

| Data | Copies today | Recovery |
| --- | --- | --- |
| Firestore data | Firestore (Google-managed, multi-zone) + each phone's offline cache + a daily encrypted backup kept 90 days (docs/BACKUP.md) | Restore from the latest backup (docs/BACKUP.md). Up to a day of changes can be lost. The first run on GitHub is not verified yet (KT-006). |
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

1. ~~Daily export~~: done as an encrypted GitHub Actions backup
   (docs/BACKUP.md). Point-in-time recovery would need billing.
2. Check the first scheduled run on GitHub succeeded (KT-006).
3. Test a restore into a scratch project once and record the time it took.
