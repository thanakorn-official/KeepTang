# Onboarding

## Flow
Welcome → User type → (Auth, Account only) → Username → Categories → Smart slips → Payment accounts → Review → Finish.
The Guest/Account is created only after setup is reviewed. Slip transactions confirmed earlier are held in memory (with fixed ids) and written after the identity exists, so a retry never duplicates them. Backing out after registering deletes the new Firebase account (and a new Guest) after confirmation; if the app is killed instead, the next launch resumes setup and offers the same cancel. Username is mandatory. Categories, Payments and Slips have **Skip**. Review lets you jump back to any step.

* Entry: `SplashScreen` → `OnboardingFlow` when there is no identity; `OnboardingFlow(resume: true)` when an identity exists but setup never finished; the old `AccountScreen` (sign-in) for signed-out account users.
* Completion flag: `app_onboarding_completed` (synced with other workspace settings). Workspaces that already have category/payment preferences count as completed, so existing users never see onboarding.

## Code map
| Area | Files |
|---|---|
| Rules / state | `onboarding/onboarding_state.dart`, `onboarding/onboarding_config.dart` (headline/subtitle keys, brand colour, default categories) |
| Host + side effects | `onboarding/onboarding_flow.dart` |
| Steps | `onboarding/steps/*`, `onboarding/onboarding_widgets.dart` |
| Slips | `screens/slip_import_screen.dart`, `widgets/slip_permission_panel.dart`, `services/slips/` (`slip_reader_service.dart`, `slip_import_planner.dart`, `slip_party_extractor.dart`, `duplicate_detector.dart`) |
| Money / balances | `utils/money.dart` (integer satang), `models/payment_account.dart`, `services/payment_account_store.dart`, `balance_calculator.dart` |
| Migration | `services/guest_migration_service.dart`, `screens/guest_upgrade_screen.dart` |
| Settings | `screens/payment_accounts_screen.dart`, `screens/slip_settings_screen.dart` (new tiles in `settings_screen.dart`) |

## Data compatibility
The dashboard stores categories and payments as name lists and references them by name. Onboarding writes those same keys (`app_categories_list`, `app_payments_list`, icon/colour maps) and adds: `app_payment_accounts_v2`, `app_balance_ledger_v2`, `app_category_kinds` (income/expense). Money in the new layer is integer satang; stored transactions keep their existing `double` baht format and are converted at the boundary.

## Known limitations
* Google sign-in is not implemented (out of scope by decision).
* Guest cloud backup is real (Firestore `guests/{id}`), but `firestore.rules` allows anyone who knows a Guest ID to read/write it. Needs real security rules/auth before production.
* Auto scan: the preference and permission handling are real, and "Scan recent photos" runs inside the import screen. The dashboard does **not** auto-run scans on launch yet.
* OCR runs on Android/iOS only. Sender/recipient/bank extraction is heuristic and only fills what it can read; everything else is flagged for review. Not tested against real slips in this session.
* Renaming/deleting entries in the old Settings "payments" list is not synced with typed accounts. Account names are locked in the new accounts screen for that reason.
* Historical balances are computed by `BalanceCalculator` (tested) but no screen displays a balance-over-time view yet; accounts are labelled "Estimated" until history is confirmed complete.
* Guest→Account migration copies; it never deletes Guest cloud data. Not exercised against a live Firestore (tested with a fake store).
