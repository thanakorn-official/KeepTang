# Data flow

| Data | Where it starts | Where it goes | Protected by |
| --- | --- | --- | --- |
| Slip images | Phone gallery / camera | Read on the phone by ML Kit; **not uploaded** | Android storage permissions |
| Text read from slips (amount, date, reference) | ML Kit on the phone | Saved as a transaction in Firestore | Firestore rules (owner only) |
| Transactions, categories, settings | Typed or confirmed by the user | `users/{uid}/…` or `guests/{id}/…` in Firestore, plus the on-device offline cache | Firestore rules; TLS in transit; Google encryption at rest |
| Email and password | Sign-up / sign-in screen | Firebase Auth only (the app never stores the password) | Firebase Auth |
| Guest recovery key | Generated on the phone | SharedPreferences on the phone; document id under `guests/{id}/keys` | Rules: no read or list of `keys` |
| Typed account balances, UI preferences | Settings screens | SharedPreferences on the phone | Android app sandbox; not in backups (`allowBackup=false`) |
| Home-screen widget (each account's name, color, balance and category shares for today, this week, this month and this year) | The app, from data already on the phone | The widget's own SharedPreferences (plus which account each widget shows), then the launcher draws it; the widget never goes online | Amounts show by default and can be hidden as •••• in Settings; cleared on sign-out, on deleting data, and when the app opens with nobody signed in; "show amounts" goes back to the default on sign-out |
| Update check | App | GET to GitHub Releases API (public data only) | HTTPS |

## Trust boundaries

1. **Phone ↔ Firebase.** Everything the app sends can also be sent by a
   modified app or a script holding the public Firebase config. The rules are
   written with that in mind: they never trust the client to behave.
2. **Phone ↔ GitHub.** The app downloads APKs only from this repository's
   releases. Android verifies the signature on install; an APK signed with a
   different key cannot replace the installed app.
