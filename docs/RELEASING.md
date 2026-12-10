# ปล่อยเวอร์ชันใหม่ (Releases)

ทุกครั้งที่ push ขึ้น `main` GitHub Actions จะทำให้เองทั้งหมด:

1. ตั้งเลขเวอร์ชันใหม่ (เช่น 1.5.1 → 1.5.2) และเลข build ที่สูงขึ้นเสมอ
2. `flutter analyze` และ `flutter test` (ถ้าไม่ผ่าน จะไม่ปล่อย)
3. build APK ที่เซ็นด้วยกุญแจเดียวกับแอปที่ติดตั้งอยู่
4. สร้าง Release `vX.Y.Z` พร้อมไฟล์ `KeepTang-vX.Y.Z.apk` และรายการสิ่งที่เปลี่ยน

แอปในเครื่องจะเช็ก Release ล่าสุดเอง (อย่างมากวันละ 2 ครั้ง) แล้วถามว่าจะอัปเดตไหม
หรือกดเช็กเองได้ที่ การตั้งค่า › เกี่ยวกับเก็บตัง › ตรวจหาอัปเดต

ไฟล์ workflow: [`.github/workflows/release.yml`](../.github/workflows/release.yml)

## ตั้งค่าครั้งแรก: ใส่ Secrets 6 ตัว

ไฟล์ Firebase และกุญแจเซ็นแอปไม่อยู่ใน git จึงต้องใส่เป็น Secrets ของ repo:
**Settings › Secrets and variables › Actions › New repository secret**

เปิด PowerShell ที่โฟลเดอร์โปรเจกต์ แล้วรันทีละบรรทัด
แต่ละบรรทัดจะคัดลอกค่าไว้ในคลิปบอร์ด ให้วางลงช่อง Secret ที่ชื่อตรงกัน

| Secret | ค่า |
| --- | --- |
| `GOOGLE_SERVICES_JSON` | `[Convert]::ToBase64String([IO.File]::ReadAllBytes((Resolve-Path "android\app\google-services.json"))) \| Set-Clipboard` |
| `FIREBASE_OPTIONS_DART` | `[Convert]::ToBase64String([IO.File]::ReadAllBytes((Resolve-Path "lib\firebase_options.dart"))) \| Set-Clipboard` |
| `KEYSTORE_BASE64` | `[Convert]::ToBase64String([IO.File]::ReadAllBytes("$env:USERPROFILE\.android\debug.keystore")) \| Set-Clipboard` |
| `KEYSTORE_PASSWORD` | `android` |
| `KEY_ALIAS` | `androiddebugkey` |
| `KEY_PASSWORD` | `android` |

ถ้าขาดตัวไหน workflow จะหยุดตั้งแต่ขั้นแรกและบอกชื่อ Secret ที่ขาด

### ทำไมใช้กุญแจ debug ของเครื่องนี้

APK ที่ติดตั้งอยู่ตอนนี้เซ็นด้วยกุญแจนี้ Android จะยอมให้อัปเดตทับได้
ก็ต่อเมื่อเซ็นด้วยกุญแจเดิมเท่านั้น ถ้าเปลี่ยนกุญแจ ทุกเครื่องต้องถอนแอปแล้วติดตั้งใหม่
(ผู้ใช้โหมด Guest จะเสียข้อมูลที่ผูกกับเครื่อง) อย่าแชร์ไฟล์ `debug.keystore` ให้ใคร

## เลขเวอร์ชัน

- เวอร์ชันใหม่ = เวอร์ชันที่ใหม่กว่าระหว่าง `pubspec.yaml` กับ Release ล่าสุด แล้วบวก patch 1
- อยากขึ้นเวอร์ชันใหญ่: แก้ `version:` ใน `pubspec.yaml` เช่นเป็น `1.6.0+9` → ครั้งถัดไปได้ 1.6.1
- เลข build = เลขหลัง `+` ใน pubspec + ลำดับการรันของ workflow จึงเพิ่มขึ้นทุกครั้ง

## ไม่อยากให้ปล่อยเวอร์ชัน

- แก้แค่ไฟล์ `.md`, `docs/`, `test/`, `tool/`, `.gitignore` หรือ `LICENSE` จะไม่ปล่อยเอง เพราะ APK ไม่เปลี่ยน
- ใส่ `[skip ci]` ในข้อความ commit
- สั่งปล่อยเองได้ที่แท็บ **Actions › Release APK › Run workflow**
