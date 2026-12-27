<p align="center">
  <b>English</b> &nbsp;·&nbsp; <a href="README.th.md">ไทย</a>
</p>

<p align="center">
  <img src="docs/readme/banner-en.jpg" width="100%" alt="KeepTang (เก็บตัง): turn your bank slips into a budget. An income and expense app for Android">
</p>

<p align="center">
  <a href="https://github.com/thanakorn-official/KeepTang/releases/latest"><img src="docs/readme/download-en.png" width="300" alt="Download the APK, free for Android 7.0 and later"></a>
  <br>
  <a href="https://github.com/thanakorn-official/KeepTang/releases/latest"><img src="https://img.shields.io/github/v/release/thanakorn-official/KeepTang?label=latest&color=5b5c5f&labelColor=2f3033" alt="Latest version"></a>
</p>

Every time you transfer money, your banking app saves a slip to your photos.
**KeepTang** turns those slips into a record of your money.

Pick a slip, and the app reads the amount, date, time and reference number.
Check it, tap save, and your account balance updates.

<table align="center">
  <tr>
    <td align="center">📸<br><b>Slip to entry</b><br><sub>in a few seconds</sub></td>
    <td align="center">🏦<br><b>7 Thai apps</b><br><sub>banks and e-wallets</sub></td>
    <td align="center">🔒<br><b>Slips never leave</b><br><sub>your phone</sub></td>
    <td align="center">🆓<br><b>Free</b><br><sub>no ads, no sign-up needed</sub></td>
  </tr>
</table>

<p align="center">
  <img src="docs/readme/1-dashboard-en.jpg" width="32%" alt="Home: the balance of every account and a chart split by account">
  <img src="docs/readme/2-slips-en.jpg" width="32%" alt="Slip scanning: pick slips from the album, take a photo, or find every slip on the phone">
  <img src="docs/readme/3-add-en.jpg" width="32%" alt="Add a transaction: the app suggests a title, amount and category from your history">
</p>
<p align="center">
  <img src="docs/readme/4-accounts-en.jpg" width="32%" alt="My accounts: banks, e-wallets and cash, each with its balance">
  <img src="docs/readme/5-history-en.jpg" width="32%" alt="Day-by-day history with filters and search">
  <img src="docs/readme/6-categories-en.jpg" width="32%" alt="Categories with your own icons and colours">
</p>

<p align="center"><sub>The screens are shown in Thai. Switch the app to English in Settings › Language.</sub></p>

## Features

**📄 Reads your slips**
- Pick slips from your album, take a photo, or let the app find every slip on your phone.
- See which slips are ready to save and which need a second look.
- Get a warning before you save a slip whose reference number is already recorded.
- Tested with real slips from K PLUS, MAKE by KBank, Krungthai NEXT, PaoTang, TrueMoney, Rabbit and Dime!

**👛 Shows every wallet**
- Keep banks, e-wallets and cash apart, each with its own balance.
- Record expenses, income and transfers between your own accounts.
- Tap the income or expense total to see only that side of the chart.

**⚡ Logs repeats in one tap**
- Tap a shortcut from your history to fill the title, amount and category at once.
- Start typing and the app suggests past items with their last price.

**🔎 Lets you look back**
- See your history day by day, filtered by type, category or account.
- Search by title, amount, date or reference number.
- Edit or delete many items at once, and restore deleted ones from the trash.

**🎨 Stays easy to use**
- Start right away without signing up, or sign up with email to keep your data safe.
- Short, skippable tours on the main screens.
- Choose Thai or English, light or dark, and one of 8 colours.
- The app tells you when there's a new version and installs it for you.

## Install

1. Open the [latest release](https://github.com/thanakorn-official/KeepTang/releases/latest) and download the `.apk` file.
2. Open the file on your phone.
   If Android asks about installing unknown apps, allow it for the app you opened the file with, such as Chrome or Files.
3. That's it. Future versions arrive inside the app.
   To check yourself, go to Settings › About KeepTang › Check for updates.

Needs Android 7.0 or later.

## Your data

- **Slips stay on your phone.** The app reads them on the device, and slip images are never uploaded.
- **Transactions sync to Firebase**, so you don't lose them when you change phones.
- **Only you can open your data.** Email accounts belong to their owner.
  Guest mode is tied to your phone and comes with a private recovery code, so you can move to a new phone without signing up. Keep the code to yourself, like a password.
- **No backups to strangers.** App data is left out of Android's cloud backup.
- **Always check the amount before saving.** A blurry photo can be misread, and the app never guesses digits it can't read.

## How accurate is it?

Measured with the app's own reader on sample slips with known answers:

| What was measured | Result |
| --- | --- |
| K PLUS reference number, every character right | 75 of 78 slips |
| TrueMoney date and time | 23 of 24 slips |
| Rabbit date and time | 19 of 20 slips |
| Bank or app recognised from its logo (7 apps) | 430 of 446 right, 15 not named, 1 wrong |

The reader was tuned on these same slips, so slips it has never seen may be read less accurately.

## Development & Design System

Shared design and motion tokens live in `lib/utils/app_tokens.dart` and are wired into `lib/utils/app_theme.dart`:
- `AppSpacing`, `AppRadius`, `AppElevation`, `AppShadows`, `AppTypography`, and `AppSizes.minTap` (`48dp`).
- `AppMotion` (`short`, `medium`, `long`, `stagger`, curves, and `AppMotion.duration(context, d)` respecting `MediaQuery.disableAnimationsOf(context)`).
- Consistent `SharedAxisPageTransitionsBuilder` page transitions via `PageTransitionsTheme`.

Run locally with:
```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

## Questions

**Do I need an account?**
No. Open the app and start. Sign up with email later if you want, and your entries come with you.

**Which banks does it read?**
K PLUS, MAKE by KBank, Krungthai NEXT, PaoTang, TrueMoney, Rabbit and Dime!. You can also type any entry yourself.

**I got a new phone. How do I get my data back?**
Email account: sign in. Guest mode: open Settings › Account management on the old phone, copy the recovery code, and enter it on the new one.

**Does it cost anything?**
No. KeepTang is free, with no ads and no in-app purchases.

<p align="center">
  <a href="https://github.com/thanakorn-official/KeepTang/releases/latest"><img src="docs/readme/download-en.png" width="300" alt="Download KeepTang"></a>
</p>

---

Made by [thanakorn-official](https://github.com/thanakorn-official). © 2026 Thanakorn Ruenayu. The code is under the [MIT](LICENSE) license: use it as you like, and keep the name of its author. The names and logos of the banks belong to the banks.
