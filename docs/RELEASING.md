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
| `KEYSTORE_BASE64` | `Get-Content "$env:USERPROFILE\KeepTang-signing\keeptang-release.jks.b64" -Raw \| Set-Clipboard` |
| `KEYSTORE_PASSWORD` | `((Get-Content "$env:USERPROFILE\KeepTang-signing\keeptang-release-secrets.txt") -match '^KEYSTORE_PASSWORD' -split '= ')[1] \| Set-Clipboard` |
| `KEY_ALIAS` | `keeptang` |
| `KEY_PASSWORD` | ค่าเดียวกับ `KEYSTORE_PASSWORD` |

ถ้าขาดตัวไหน workflow จะหยุดตั้งแต่ขั้นแรกและบอกชื่อ Secret ที่ขาด

### กุญแจเซ็นแอป

- ตั้งแต่ v1.5.9 ใช้กุญแจ release ของ KeepTang (`CN=KeepTang`) แทนกุญแจ debug ของเครื่อง
  ที่ใช้มาถึง v1.5.8 (รหัสผ่านของกุญแจ debug ใครก็รู้ ดู KT-011)
- ตัวไฟล์อยู่ที่ `%USERPROFILE%\KeepTang-signing\keeptang-release.jks` ไม่อยู่ใน git
  เก็บไฟล์นี้และรหัสผ่านไว้ใน password manager **ถ้าหาย จะออกอัปเดตทับแอปเดิมไม่ได้อีก**
- workflow เช็ก SHA-256 ของใบรับรองใน APK ทุกครั้ง (`EXPECTED_CERT_SHA256`)
  ถ้าไม่ตรง จะหยุดและไม่ปล่อยเวอร์ชัน
- Android ยอมให้อัปเดตทับได้ก็ต่อเมื่อเซ็นด้วยกุญแจเดิมเท่านั้น เครื่องที่ติดตั้ง v1.5.8 หรือเก่ากว่า
  ต้องถอนแอปแล้วติดตั้ง v1.5.9 ใหม่ครั้งเดียว

## เลขเวอร์ชัน

- เวอร์ชันใหม่ = เวอร์ชันที่ใหม่กว่าระหว่าง `pubspec.yaml` กับ Release ล่าสุด แล้วบวก patch 1
- อยากขึ้นเวอร์ชันใหญ่: แก้ `version:` ใน `pubspec.yaml` เช่นเป็น `1.6.0+9` → ครั้งถัดไปได้ 1.6.1
- เลข build = เลขหลัง `+` ใน pubspec + ลำดับการรันของ workflow จึงเพิ่มขึ้นทุกครั้ง

## ไม่อยากให้ปล่อยเวอร์ชัน

- แก้แค่ไฟล์ `.md`, `docs/`, `test/`, `tool/`, `.gitignore` หรือ `LICENSE` จะไม่ปล่อยเอง เพราะ APK ไม่เปลี่ยน
- ใส่ `[skip ci]` ในข้อความ commit
- สั่งปล่อยเองได้ที่แท็บ **Actions › Release APK › Run workflow**
