# Settings Account Management Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Move account controls into a dedicated page opened from Settings and let Guest users permanently delete their own Guest account data.

**Architecture:** Keep a single adaptive `AccountManagementScreen` for member and Guest sessions. Add Guest-scoped Firestore cleanup to `GuestService`, and keep local Guest identity/preferences until cloud deletion succeeds. Preserve the existing member deletion flow and reuse its account actions on the new page.

**Tech Stack:** Flutter/Dart, Firebase Authentication, Cloud Firestore, SharedPreferences, existing `T` localization map.

**Spec:** `docs/superpowers/specs/2026-12-06-settings-account-management-design.md`

The user also directed removing `assets/branding` and using the existing `assets/Logo.png` as the app logo.

## Global Constraints

- Settings opens one dedicated Account Management page for both account types.
- Delete only the active member UID or active Guest ID data.
- Delete Guest transaction documents in batches of at most 400.
- Keep local Guest session keys until cloud deletion succeeds; retain global theme/language preferences.
- Guest ID confirmation guards against accidents but does not verify ownership under current Firestore rules.
- Preserve Thai/English localization and light/dark theme behavior.
- Replace all runtime and build-time `assets/branding` references with `assets/Logo.png` (and a square composite derived from it for launcher formats without background layers), then remove the branding directory.

## Review Focus

- A Guest cloud deletion failure must leave the Guest session active and retryable.
- An empty Guest transactions collection must still delete preferences and root documents.
- Deletion of more than 400 Guest transactions must complete across multiple batches.
- A typed ID differing by one character must not enable final Guest deletion.
- Member-only controls must not appear in a Guest session, and Guest-only controls must not appear for members.
- Global preferences and other account data must remain untouched.

---

### Task 1: Add Guest account data deletion

**Files:**
- Modify: `lib/services/guest_service.dart`

**Interfaces:**
- Add `GuestService.deleteCurrentGuest() -> Future<void>`.
- The method captures the active Guest ID, deletes only `guests/{id}/transactions/*` in batches of at most 400, deletes `settings/preferences`, then deletes the Guest root document. After cloud cleanup, remove `guest_id`, `guest_username`, both legacy migration markers, and the six existing Guest custom-setting preference keys; then clear in-memory Guest identity.

- [ ] Implement paginated/batched transaction deletion without clearing local identity before cloud cleanup completes.
- [ ] Delete the Guest settings and root documents after all transactions are removed.
- [ ] Clear only the active Guest local keys after successful cloud deletion; propagate failures without clearing the session.
- [ ] Review the zero-transaction, multi-batch, and Firestore-failure paths.

### Task 2: Move account actions to a dedicated page

**Files:**
- Create: `lib/screens/account_management_screen.dart`
- Modify: `lib/screens/settings_screen.dart`
- Modify: `lib/utils/l10n.dart`
- Modify: `lib/services/guest_service.dart` (only if UI-facing helper access is needed)

**Interfaces:**
- `AccountManagementScreen` adapts its content to `AccountService.user` or `GuestService.hasActiveGuest`.
- Settings account summary navigates to `AccountManagementScreen`.
- Member controls continue using existing `AccountService` operations.
- Guest deletion calls `GuestService.deleteCurrentGuest()`.

- [ ] Move member profile, email/password, sign-out, and deletion actions out of Settings and into the new page.
- [ ] Move Guest rename, copy ID, sign-in/register, and sign-out actions into the new page.
- [ ] Add Guest deletion confirmation that requires exact active Guest ID text before enabling deletion.
- [ ] On successful Guest or member deletion, return to Splash; on cloud failure keep the Guest page/session and show a retryable error.
- [ ] Add Thai and English strings for page title, action labels, confirmation, progress, success, and failure states.
- [ ] Keep general Settings controls on Settings and preserve the existing approved visual style, light/dark support, and readable destructive-action hierarchy.
- [ ] Review both account types and confirm the two screens show only relevant controls.

### Task 3: Replace bundled branding assets

**Files:**
- Create: `assets/LogoIcon.png` (evergreen square composite derived from `assets/Logo.png`)
- Modify: `lib/widgets/app_logo.dart`
- Modify: `pubspec.yaml`
- Modify: `README.md`
- Modify: `tool/generate_branding.py` and `tool/branding-requirements.txt` as needed, or remove them if their generated workflow no longer applies.
- Delete: `assets/branding/`

**Interfaces:**
- AppLogo and native splash render `assets/Logo.png` on an evergreen background so the white transparent mark remains visible in light and dark themes.
- Launcher icon generation uses the evergreen composite derived from `Logo.png` and the source image for Android's adaptive foreground.

- [ ] Replace in-app SVG logo composition with the provided PNG logo.
- [ ] Create a square evergreen launcher image from Logo.png; use it for regular launcher formats and keep Logo.png as Android adaptive foreground.
- [ ] Update Flutter and native splash asset references to use Logo.png with a visible background.
- [ ] Remove or adapt the old branding generator so it does not reference deleted inputs.
- [ ] Delete only `assets/branding/` and confirm no executable config/code references it.
- [ ] Replace the deleted README banner reference with a visible Logo.png treatment.
- [ ] Run `flutter pub get` and regenerate launcher/splash resources from the updated Logo.png configuration.

### Task 4: Analyze and run the debug build

**Files:**
- No additional files.

- [ ] Run `flutter analyze` from the Flutter project root and resolve issues caused by this change.
- [ ] Run `flutter run -d emulator-5554 --debug` and inspect Settings-to-Account-Management navigation in Guest and member states if available.
- [ ] Do not run destructive deletion against a real account; inspect the flow without deleting production data.


