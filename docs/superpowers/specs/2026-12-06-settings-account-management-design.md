# Settings Account Management Design

## Intent

Give the Settings screen one clear entry to a dedicated Account Management page. On that page, the currently active account can manage its profile and permanently delete its own account, including Guest accounts.

## Goals

- Settings shows an account summary and opens a separate Account Management page.
- The page adapts to the active account type.
- Members retain their current profile, verified email change, password reset, sign-out, and account deletion actions.
- Guests can rename the profile, copy their Guest ID, sign in/register, sign out, and permanently delete their own Guest data.
- Permanent deletion removes account-scoped cloud data and local identity/preferences for the active account only.
- Thai and English copy and light/dark themes remain supported.

## Non-goals

- Admin account management or deleting another person's account.
- Changing the Guest authentication or ownership model, Firestore rules, or migrating Guest records.
- Deleting global app preferences such as language and theme.
- Redesigning screens outside Settings and Account Management.

## Approaches

1. **One adaptive Account Management page (selected):** Settings opens the same page for every session; the page shows member or Guest actions based on the active account. This matches the requested single Settings destination and keeps navigation consistent.
2. **Separate member and Guest pages:** This gives each account type a dedicated route, but duplicates navigation and page structure without adding capability.

The user requested Account Management as a page within Settings; use approach 1.

## Experience and behavior

### Settings entry

Replace the account action list in Settings with a concise account summary row/card. Tapping it opens `AccountManagementScreen`. Keep general settings and theme/language controls on Settings.

### Member account

Move the existing member account actions to the Account Management page: display name, verified email change, password reset email, sign-out, and permanent account deletion. Deletion continues to require current-password reauthentication. On success, clear the member session and return to Splash; on failure, retain a retryable session and show the reason.

### Guest account

Show the Guest display name and Guest ID, with actions to edit the name, copy the ID, sign in/register, sign out, and delete this Guest account. Deletion confirmation displays the active Guest ID and requires the user to type that exact ID before enabling the final delete action.

Delete Guest data in this order: all documents in `guests/{guestId}/transactions` in batches of at most 400; `guests/{guestId}/settings/preferences`; then `guests/{guestId}`. Only after cloud deletion succeeds, clear the current local Guest ID/name, Guest migration markers, and six Guest custom-setting keys. Preserve unrelated account data and global theme/language preferences. If cloud deletion fails, keep the active Guest session and local data so deletion can be retried. Navigate to Splash after full success.

## Data and security constraints

Guest cloud data is stored under `guests/{guestId}`. Current Firestore rules allow public read/write access to Guest paths, so knowledge of a Guest ID does not prove ownership. Typed-ID confirmation is an accidental-deletion guard only; a person who knows another Guest ID can still target it under the existing rules. A secure ownership/authentication redesign is outside this scope and remains a known limitation. Do not imply that typed confirmation makes Guest deletion authorization secure.

Member deletion continues to operate only on the signed-in member's UID-scoped documents and local preference prefix. Firebase Auth deletion and Firestore cleanup are not atomic; report partial completion accurately and retain a usable retry path where possible.

## Visual direction

Keep the existing approved Settings visual direction and apply it consistently to the new Account Management page: clear hierarchy, readable account identity, separated normal and destructive actions, accessible contrast, and responsive light/dark styling. Do not change Dashboard or unrelated screens.

Use the existing `assets/Logo.png` for in-app and native splash branding. The provided mark is white with transparent background, so place it on the app's evergreen color wherever a background is needed. Use a square evergreen composite derived from `Logo.png` for launcher formats that do not provide a background layer. Remove the obsolete `assets/branding` directory and references to it.

## Acceptance criteria

- Settings account summary navigates to one dedicated Account Management page.
- Member sessions see member-only actions; Guest sessions see Guest actions.
- Guest deletion requires exact Guest ID confirmation and deletes its transactions, preferences document, and root document before clearing local Guest session keys.
- Failure to delete Guest cloud data leaves the Guest session intact and retryable.
- Successful deletion returns to Splash; global theme/language settings and other accounts' data remain intact.
- Member deletion safeguards and existing account actions continue to work.
- Thai/English localization and light/dark themes work on both pages.
