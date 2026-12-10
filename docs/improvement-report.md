# Smart add: improvement report

Only things that were run or measured are listed as verified.

## What was added
| Area | What it does | Where |
|---|---|---|
| Quick-add line | One typed line ("coffee 65 yesterday", "เติมน้ำมัน 500 เมื่อวาน") fills title, amount, date/time, income/expense, category and payment | `lib/services/quick_add_parser.dart` |
| Smart memory | Learns title → category, payment, usual price, weekday/time habits and recurring rhythm from saved transactions. Stored per user, apart from transactions, synced with settings | `lib/services/smart_memory_service.dart` |
| Suggestions | Title suggestions, shortcut chips from history (long-press to star), a hint when a price is far from the usual one (needs at least 3 past prices) | `lib/screens/add_transaction_sheet.dart` |
| Receipt items | Product lines read from a slip's text; shown as information only | `lib/services/slips/receipt_items_parser.dart` |
| Duplicate warning | Asks before saving a slip whose reference already exists | add sheet |
| Memory screen | Edit, delete (swipe), star, relearn from history, clear all | `lib/screens/smart_memory_screen.dart`, Settings |
| Learning hooks | On add, on edit (old values are taken back out), on confirmed slip import | dashboard, slip import |

No AI service is called. Everything is local rules plus the user's own history. Nothing is invented: a suggestion exists only if the user saved it.

## Verified
- `flutter analyze`: no issues. `flutter test`: 258 tests pass (22 are new for smart add, including edit/unlearn, reset, damaged data).
- On the Pixel 6 emulator (debug build): the add sheet shows the quick-add bar and history shortcuts; typing "coffee 65" is parsed to title coffee, 65.00, category food and applied with the check button; Settings shows the new "ความจำอัจฉริยะ" row; the memory screen lists what was learned from the emulator's existing history. Screenshots are in `docs/smart-add/`.
- Release APK built: `build/app/outputs/flutter-apk/app-release.apk` (118 MB, signed with the debug key because `android/key.properties` does not exist).

## Found on the device and fixed
Imported slips carry the app's own placeholder title "รายการจากสลิป". It had been learned as an item (52 uses). Placeholder titles are no longer remembered, and copies already stored are cleaned when loaded. (I did not re-open the memory screen after this last change, so the on-device effect is not re-checked; the unit test covers it.)

## Slip reading accuracy (measured on `assets/slip`, 1315 images)
Measured with **Tesseract text only**, not the app's ML Kit pipeline, so these numbers are a floor for the parser, not the app's real accuracy.
- Reference number in the K PLUS samples whose file name is the reference: the exact reference appeared in the Tesseract text for 20 of 63 images. The parser returned it correctly for 15 of the 62 in the run. Before my fix to read a code printed on the line under the label even when stray symbols follow the label, it was 0 of 62. Most remaining misses are Tesseract dropping or changing a character, which no parser can recover.
- Rabbit wallet date and time versus file name: 21 of 21 exact.
- TrueMoney date and time versus file name: 14 of 24.
- Dime file names are not the slip's reference, so no reference accuracy can be claimed for Dime.
- The parser found an amount in 912 of 1315 texts. This is not accuracy against ground truth.
- Earlier finding still stands: 56 of 95 PaoTang dates are unreadable (month garbled); those fall back to photo time and are flagged for review.

## Not done / limits
- No clipboard image paste or drag and drop (no plugin, Android-only app).
- A receipt is not split into several transactions.
- Edit-learning and slip-import learning are covered by code and unit tests but were not driven by hand on the device.
- The emulator test used the emulator's existing data, not a controlled data set.

## Update: measured with the app's real reader (ML Kit + Tesseract) on the emulator
296 sample slips (K PLUS, Dime, Rabbit, TrueMoney, Krungthai NEXT, PaoTang; the 1019 MAKE images were not run) were read by the app's own pipeline on the Pixel 6 emulator and compared with the file names.
- Amount found: 282 of 296 (found, not checked against ground truth).
- K PLUS reference, where the file name is the reference: 9 of 62 exact, 17 wrong, 36 not found. Most wrong ones read the digit 0 as the letter O (for example `CTFO1514`). A fix for exactly that case is in (`SlipOcrParser.repairBankCode`). Applying it to the logged output gives 21 of 62; this is a replay of the log, not a new run. Others were truncated by OCR (`BPM1423`) and are left as read.
- Rabbit date and time: 20 of 21 exact. TrueMoney: 14 of 24.
- Not yet looked into: why 36 of 62 K PLUS references are not found at all.

## Update: UI / robustness pass
- Skeleton loaders hold still when the system "remove animations" setting is on (they did not before).
- Fixed two real overflows found by new layout tests: the amount row of the add sheet at large system text (it now caps its own text scale at 1.15x), and the skeleton's filter chips on a 320 px wide screen.
- New `test/layout_overflow_test.dart`: add sheet at 320x568, 412x915 and 800x1280 with 1x and 2x text, and the skeleton on the same sizes.
- Light haptics on applying a quick-add line and on a successful save.
- `pubspec.yaml`: four `any` dependency versions pinned to the versions already in `pubspec.lock` (no version changed).
- `flutter doctor`: Android toolchain fine; Chrome is not installed (not a target of this app).

## Update: why K PLUS references were missed, and the fix (re-measured on the emulator)
Causes, found by reading the OCR text of the misses:
1. Top-up and bill-payment slips print an 18-digit code (no letters); the parser only knew the 12 digits + 3 letters + 5 digits shape.
2. The letter O read for 0 (`ATFO1101`) was rejected before it could be repaired.
3. Newer slips have no label; the code sits next to "ตรวจสอบสลิป".
4. The code is printed over a textured background, so the general OCR often drops or misreads digits.

Changes: the code is recognised by its shape (the first 12 digits are a timestamp: `0`, year, day of year, HHMMSS, which is checked), look-alike letters/digits are repaired, and the lower part of the slip is read again natively (crop, contrast stretch, three thresholds, English model) with a vote between the passes. The extra pass runs only for slips that print "ตรวจสอบสลิป" or "เลขที่รายการ" (74 of 79 K PLUS texts, 0 of 95 PaoTang), because it costs about as much as the first read.

Garbled Thai month abbreviations (`ค.ุย.` for ก.ย., `W.A.` for พ.ค., `๓.ค.` for ต.ค.) are resolved by matching look-alike consonants; ambiguous ones (ม.ค./มี.ค., เม.ย./มิ.ย.) are decided by the vowel mark or left empty.

Measured with the app's own reader on the Pixel 6 emulator, same 296 slips as above (file names as ground truth):
| | before | after |
|---|---|---|
| K PLUS reference exact | 9 / 62 (21 / 62 replayed) | 75 / 78 (96.2 %) |
| TrueMoney date and time | 14 / 24 | 23 / 24 |
| Rabbit date and time | 20 / 21 | 19 / 20 |

Still wrong: `DTF01091` read as `DTFO10` (digits lost), `BQR04793` read as `BQR00479` (digits shifted), and one code not found. They are left as read, not guessed.
Caveats: the thresholds were tuned on this same sample set, so the figures are optimistic for unseen slips. A K PLUS slip now takes about 7 s in a debug build on the emulator (release is faster; not measured). Other apps (Dime, PaoTang, Krungthai) were not measured for references because their file names are not the printed reference.

Offline helper: `dart run tool/slip_bench.dart <dir of OCR texts>` (reference), `--dates` (TrueMoney/Rabbit), `--coverage`.

## Update: refactor and accessibility
- Filtering, searching, sorting and grouping of the dashboard list moved out of the 4,800-line `dashboard_screen.dart` into `lib/services/transaction_list_query.dart`; default category / payment icons and colours into `lib/utils/category_style.dart`. 12 new unit tests (`test/transaction_list_query_test.dart`). The screen now delegates; its behaviour is unchanged. It is still about 4,500 lines.
- The only icon-only back button without a tooltip got one (the other two IconButtons without a tooltip are disabled placeholders in the loading skeleton).
