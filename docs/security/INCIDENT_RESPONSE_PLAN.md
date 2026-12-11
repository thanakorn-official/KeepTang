# Incident response plan

## Steps

1. **Contain.** Stop whatever is writing: close the app on the affected
   device, cut its network, or deploy tighter rules. Do not delete evidence.
2. **Assess.** Read only. Which documents changed, when (`updateTime`), by
   which device? Is personal data exposed?
3. **Tell the owner** of the data what happened, plainly, before any repair
   write.
4. **Recover** with the owner's agreement: see
   [DISASTER_RECOVERY_PLAN.md](DISASTER_RECOVERY_PLAN.md).
5. **Fix the cause** with a regression test, and log it here and in the
   vulnerability register.
6. **Breach of personal data:** if other people's data was exposed, notify
   them, and assess the PDPA 72-hour notice to the regulator.

## Incident log

### INC-2026-12-11: test run rewrote three balance-fill entries in production

- **When:** 2026-12-11 09:36 ICT (02:36 UTC).
- **Found:** about one minute later, from a changed total on the test device.
- **What happened:** while testing the guest-ownership change, a debug build
  ran on the Android emulator against the local Firebase emulators. Its
  Firestore offline cache sat in the same file a normal build uses. A normal
  (production) debug build of the previous version was then installed on the
  same device to put it back as it was. That build read the emulator data
  from the cache and re-saved three "balance fill" entries (automatic
  entries that make an account's total match the balance the user typed) to
  the **production** guest workspace of the developer's own account.
- **Documents changed:** the fill entries for three accounts (cash, Krungthai,
  Rabbit). No transaction was deleted; no other user's data was touched.
- **Containment:** the app was force-stopped and the emulator's Wi-Fi and
  mobile data were turned off.
- **Cause:** KT-008. Fixed by turning off persistence in emulator mode and by
  the new test rule in [SECURITY_POLICY.md](SECURITY_POLICY.md).
- **Recovery:** fill entries are derived data: the app recomputes them from
  the transactions and the typed balances. Status: **waiting for the owner's
  choice** of recovery (recompute from the phone, or a repair write).
- **Personal data exposure:** none beyond the owner's own data.
