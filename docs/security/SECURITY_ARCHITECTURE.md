# Security architecture

```
 Android phone                                   Google Cloud (expense-tracker-b6ec8)
 ┌───────────────────────────┐                  ┌──────────────────────────────────┐
 │ KeepTang (Flutter)        │  HTTPS / gRPC    │ Firebase Auth                    │
 │  - slip reader (ML Kit,   │ ───────────────► │  email/password, anonymous       │
 │    on device)             │                  ├──────────────────────────────────┤
 │  - Firestore offline cache│ ───────────────► │ Cloud Firestore                  │
 │  - SharedPreferences      │                  │  firestore.rules = access control│
 └───────────────────────────┘                  └──────────────────────────────────┘
          │ checks for updates (HTTPS, read only)
          ▼
   GitHub Releases (public APK)
```

## Identities

- **Member:** Firebase email/password account. Data lives in `users/{uid}`.
  Only that uid may read or write it.
- **Guest:** no sign-up. The app signs in anonymously and keeps the data in
  `guests/{guestId}`. The workspace lists the uids allowed in it in `owners`.
- **Recovery code:** `guestId:key`, where `key` is 128 random bits
  (`Random.secure`, 32 hex characters). The key is stored as the document id
  `guests/{id}/keys/{key}`. The rules check it with `exists()` and never let a
  client read or list it, so it cannot be read back from the database.

## How a guest workspace is protected

| Event | What the app does | What the rules allow |
| --- | --- | --- |
| New guest | Signs in anonymously, creates the doc with `owners: [uid]`, writes a key | `create` only if `owners == [caller]` |
| Old guest (no `owners`) | First device to open it after the update claims it | `update` that only sets `owners: [caller]` while it was empty |
| Second phone / reinstall | User types the recovery code; app adds its uid with `joinKey` | `update` adding only the caller, and only if `keys/{joinKey}` exists |
| Anyone else | — | Nothing: no `get`, no `list`, no writes |

## Other controls

- `android:allowBackup="false"`: app data is not copied to Google backup or
  `adb backup`.
- Cleartext HTTP is allowed only in debug builds, only to the local emulator
  hosts (`android/app/src/debug/res/xml/network_security_config.xml`).
- The emulator switch (`--dart-define=FIREBASE_EMULATOR_HOST`) is ignored in
  release builds, and it turns off the offline cache (see KT-008).
- Secrets are not in git: `google-services.json`, `firebase_options.dart`,
  keystores and `key.properties` are ignored; release signing uses GitHub
  secrets (docs/RELEASING.md).
- Slip images are read on the device and never uploaded.

## Not in place

App Check, MFA, email verification, server-side logging or alerting,
point-in-time recovery. See the register.
