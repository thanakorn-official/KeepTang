# Threat model

## Assets

1. Users' transaction history (amounts, payees, reference numbers): personal
   financial data.
2. Users' email addresses (Firebase Auth).
3. Guest recovery keys.
4. The Firebase project's quota and bill.
5. The release signing key and the update channel.

## Attackers

| Attacker | Can do |
| --- | --- |
| Anyone on the internet | Read the public Firebase config from the APK and call Firestore/Auth directly |
| Someone who learns a Guest ID or username | Try to open that workspace |
| A thief or a person with the unlocked phone | Use the app as its owner |
| A malicious package update | Run code inside the app or the build |

## STRIDE

| Threat | Example | Control | Status |
| --- | --- | --- | --- |
| **S**poofing | Open someone's guest workspace by typing their Guest ID | `owners` + recovery key in rules | FIXED (not deployed) |
| **T**ampering | Change another user's transactions | Owner-only writes | FIXED (not deployed) for guests; PASS for members |
| **T**ampering | Write huge or wrongly typed documents | `validTransaction`, `validGuestFields` | FIXED (not deployed) |
| **R**epudiation | Deny having changed data | Only Firestore's own audit logs (not enabled) | OPEN |
| **I**nformation disclosure | List all guests and read them | No `list`; owner-only `get` | FIXED (not deployed) |
| **I**nformation disclosure | Pull app data with `adb backup` | `allowBackup=false` | FIXED (not released) |
| **I**nformation disclosure | Shoulder-surf or share the recovery code | Warning in the UI; code can be rotated by deleting keys (manual) | PARTIAL |
| **D**enial of service | Script floods writes to run up the bill | Size limits only; no App Check, no rate limit | OPEN |
| **E**levation of privilege | Add yourself to `owners` without the key | Rules allow only claim-when-empty or key-proven join | FIXED (not deployed) |
| **E**levation of privilege | Install a fake update | Android signature check; downloads only from this repo | PASS (by design, not pen-tested) |

## Residual risks

- **Claim race on old guests:** a guest created before `owners` existed can
  be claimed by whoever opens it first after the new app ships. The owner's
  own devices normally do this within seconds of starting the app, but an
  attacker who already knows the Guest ID could race them. This window closes
  for good once each old guest has been opened once.
- **No App Check:** a script with the public config can still create its own
  anonymous accounts and its own guest workspaces (but cannot reach anyone
  else's).
