# Rollout plan: guest ownership and the new rules

The new rules refuse any device that is not in a guest's `owners`. Devices
add themselves only when the **new** app runs while the **old** rules still
let them. So the order matters.

| Step | Who | Done when |
| --- | --- | --- |
| 1. Turn on Authentication › Sign-in method › Anonymous in the Firebase console | Maintainer | Provider shows "Enabled" (done 2026-12-11) |
| 2. Release the new APK | Maintainer (push to `main`) | Release on GitHub |
| 3. Update and open the app on **every** device that uses a guest workspace | Each user | Workspace doc has the device in `owners` (both guests claimed) |
| 4. Deploy rules: `firebase deploy --only firestore:rules` | Maintainer | Deployed 2026-12-11 |
| 5. Check: a signed-out REST read of a guest path returns `PERMISSION_DENIED`; the app still works on each device | Maintainer | 403 confirmed; app check by the owner |

## Who gets locked out

- A device still on an old version after step 4: it cannot read or write
  guest data until it updates. Updating fixes it only if the workspace was
  claimed by some device first; otherwise the first updated device claims it.
- A device that was never opened between steps 2 and 4 and is not the
  claimer: it must enter the recovery code from a device that is an owner.
- Email (member) accounts are not affected.

## Rollback

- App: the previous APK still works with the old rules.
- Rules: see [DISASTER_RECOVERY_PLAN.md](DISASTER_RECOVERY_PLAN.md). Roll
  back only in an emergency; it reopens KT-001.
