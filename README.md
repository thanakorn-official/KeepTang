<div align="center">
  <table align="center"><tr><td bgcolor="#0A665E" align="center"><img src="./assets/Logo.png" width="180" alt="KeepTang — เก็บตัง" /></td></tr></table>
  <p><strong>บันทึกรายรับ รายจ่าย และการโอนเงินในที่เดียว</strong></p>
  <p>ดูยอดคงเหลือ แยกบัญชีตามที่ใช้จริง และเพิ่มรายการจากสลิปได้</p>
  <p>
    <a href="https://github.com/thanakorn-official/KeepTang/releases/download/1.4.6/KeepTang-1.4.6.apk"><img src="https://img.shields.io/badge/Android-Download%20APK-0A665E?style=for-the-badge&amp;logo=android&amp;logoColor=white" alt="ดาวน์โหลด APK สำหรับ Android" /></a>
    <a href="https://github.com/thanakorn-official/KeepTang/releases"><img src="https://img.shields.io/badge/GitHub-Releases-24292F?style=for-the-badge&amp;logo=github" alt="GitHub Releases" /></a>
  </p>
  <p>
    <a href="#ฟังก์ชัน">ฟังก์ชัน</a> ·
    <a href="#ภาพตัวอย่าง">ภาพตัวอย่าง</a> ·
    <a href="#สิ่งที่ใช้">สิ่งที่ใช้</a> ·
    <a href="#โครงสร้างโปรเจกต์">โครงสร้าง</a> ·
    <a href="#ข้อควรระวัง">ข้อควรระวัง</a>
  </p>
</div>

---

## ดาวน์โหลด APK

**เวอร์ชันที่เผยแพร่ล่าสุด: KeepTang 1.4.6 สำหรับ Android** · [ดาวน์โหลด KeepTang-1.4.6.apk](https://github.com/thanakorn-official/KeepTang/releases/download/1.4.6/KeepTang-1.4.6.apk) · [ดูทุกเวอร์ชัน](https://github.com/thanakorn-official/KeepTang/releases)

โค้ดในรีโปนี้เป็นเวอร์ชัน **1.5.0** ซึ่งมีฟังก์ชันเพิ่มรายการแบบเร็วและความจำอัจฉริยะที่ยังไม่อยู่ในไฟล์ 1.4.6 ด้านบน ดูวิธี build ได้ที่ [สร้างไฟล์ APK เอง](#สร้างไฟล์-apk-เอง)

## ฟังก์ชัน

| ฟังก์ชัน | ทำอะไรได้บ้าง |
| --- | --- |
| **บันทึกรายการ** | เพิ่มหรือแก้ไขรายรับ รายจ่าย และการโอนระหว่างบัญชี |
| **แดชบอร์ด** | ดูยอดคงเหลือและกราฟรายรับรายจ่ายตามช่วงเวลาและหมวดหมู่ |
| **เพิ่มรายการแบบเร็ว** | พิมพ์บรรทัดเดียว เช่น `กาแฟ 65 เมื่อวาน` หรือ `+เงินเดือน 30000` แล้วแอปแยกชื่อ ยอด วันที่ ประเภท หมวด และบัญชีให้ตรวจก่อนบันทึก พร้อมชิปทางลัดจากรายการที่ใช้บ่อยและคำเตือนเมื่อราคาต่างจากที่เคยจ่ายมาก |
| **ความจำอัจฉริยะ** | แอปจำชื่อรายการ ราคา หมวด และบัญชีที่คุณใช้จริง แยกเก็บต่อผู้ใช้ แก้ ลบ หรือรีเซ็ตได้ที่ ตั้งค่า > ความจำอัจฉริยะ ไม่เรียก AI ทุกครั้งที่เพิ่มรายการ |
| **เพิ่มจากสลิป** | ดึงยอดเงิน วันที่ เวลา และเลขอ้างอิงจากภาพ แล้วตรวจแก้ก่อนบันทึก รองรับสลิป K PLUS, TrueMoney, Rabbit, เป๋าตัง, กรุงไทย NEXT และอื่น ๆ พร้อมเตือนเมื่อเลขอ้างอิงซ้ำกับรายการเดิม |
| **ค้นหาและจัดการรายการ** | ค้นหาด้วยชื่อ เลขอ้างอิง หรือ Firebase ID กรอง เรียงลำดับ และจัดการหลายรายการได้ |
| **บัญชีของฉันและหมวดหมู่** | แยกเงินสดออกจากบัญชีธนาคาร และใช้ไอคอนช่วยแยกหมวดหมู่ |
| **ถังขยะและส่งออก** | กู้คืนรายการที่ลบ และส่งออกข้อมูลเป็น CSV หรือรายงาน PDF |
| **บัญชีสมาชิก** | สมัครและเข้าสู่ระบบด้วยอีเมล ขอลิงก์ตั้งรหัสผ่านใหม่ หรือกลับเข้าโหมด Guest ด้วย ID เดิม |
| **หน้าตาแอป** | รองรับภาษาไทยและอังกฤษ พร้อมธีมสว่างและมืด |

## ภาพตัวอย่าง

กดภาพเพื่อดูขนาดเต็ม

<div align="center">
  <table>
    <tr>
      <td align="center"><a href="./screenshot/Dashboard.png"><img src="./screenshot/Dashboard.png" width="210" alt="แดชบอร์ดและยอดคงเหลือ" /></a><br /><strong>แดชบอร์ด</strong></td>
      <td align="center"><a href="./screenshot/AddTransaction.png"><img src="./screenshot/AddTransaction.png" width="210" alt="ฟอร์มเพิ่มรายการ" /></a><br /><strong>เพิ่มรายการ</strong></td>
      <td align="center"><a href="./screenshot/SlipAdd.png"><img src="./screenshot/SlipAdd.png" width="210" alt="เพิ่มรายการจากสลิป" /></a><br /><strong>อ่านสลิป</strong></td>
    </tr>
    <tr>
      <td align="center"><a href="./screenshot/Search.png"><img src="./screenshot/Search.png" width="210" alt="ค้นหารายการ" /></a><br /><strong>ค้นหา</strong></td>
      <td align="center"><a href="./screenshot/Categories.png"><img src="./screenshot/Categories.png" width="210" alt="จัดการหมวดหมู่" /></a><br /><strong>หมวดหมู่</strong></td>
      <td align="center"><a href="./screenshot/Setting.png"><img src="./screenshot/Setting.png" width="210" alt="หน้าตั้งค่า" /></a><br /><strong>ตั้งค่า</strong></td>
    </tr>
  </table>
</div>

## สิ่งที่ใช้

| ส่วนของแอป | เทคโนโลยี |
| --- | --- |
| หน้าจอและฟอร์ม | Flutter · Dart |
| ระบบบัญชีและฐานข้อมูล | Firebase Authentication · Cloud Firestore |
| อ่านข้อความจากสลิป | Google ML Kit · Tesseract OCR สำหรับภาษาไทยบน Android |
| กราฟและการตั้งค่าในเครื่อง | FL Chart · SharedPreferences |

## โครงสร้างโปรเจกต์

```text
KeepTang/
├── lib/
│   ├── main.dart       จุดเริ่มของแอป
│   ├── screens/        หน้าจอสมาชิก แดชบอร์ด และตั้งค่า
│   ├── services/       บัญชี อ่านสลิป ความจำอัจฉริยะ ตัวแยกข้อความ และส่งออกข้อมูล
│   ├── models/         โครงสร้างข้อมูลรายการ
│   ├── widgets/        ส่วนประกอบหน้าจอที่ใช้ซ้ำ
│   └── utils/          ภาษา ธีม และสไตล์หมวดหมู่
├── android/            ส่วน Android และโมเดล OCR
├── assets/Logo.png    โลโก้แอป
├── screenshot/         ภาพหน้าจอตัวอย่าง
├── docs/               เอกสารและภาพประกอบฟังก์ชันเพิ่มรายการอัจฉริยะ
├── test/               ชุดทดสอบ
├── tool/               เครื่องมือวัดความแม่นยำการอ่านสลิป
├── IMPROVEMENT_REPORT.md  รายงานการปรับปรุงและผลการวัดจริง
├── firestore.rules     กฎการเข้าถึงข้อมูล
└── pubspec.yaml        เวอร์ชันและแพ็กเกจที่ใช้
```

## สร้างไฟล์ APK เอง

ต้องมี [Flutter](https://docs.flutter.dev/get-started/install) และ Android SDK

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

ไฟล์อยู่ที่ `build/app/outputs/flutter-apk/app-release.apk` ถ้าไม่มีไฟล์ `android/key.properties` ระบบจะลงนามด้วย debug key ซึ่งติดตั้งทดสอบได้ แต่ใช้ส่งขึ้น Play Store ไม่ได้ ต้องสร้าง keystore ของตัวเองก่อน

## ความแม่นยำการอ่านสลิป

วัดด้วยตัวอ่านจริงของแอปบน emulator กับสลิปตัวอย่าง 296 ใบ โดยใช้ชื่อไฟล์เป็นเฉลย

| รายการ | ผลที่วัดได้ |
| --- | --- |
| เลขอ้างอิง K PLUS ตรงทุกตัวอักษร | 75 จาก 78 (96.2%) |
| วันที่และเวลา TrueMoney | 23 จาก 24 |
| วันที่และเวลา Rabbit | 19 จาก 20 |

ตัวเลขนี้จูนกับสลิปชุดเดียวกัน สลิปใบใหม่ที่ไม่เคยเห็นอาจแม่นยำน้อยกว่า และยังไม่ได้วัดเลขอ้างอิงของแอปอื่น รายละเอียดและข้อจำกัดอยู่ใน [IMPROVEMENT_REPORT.md](./IMPROVEMENT_REPORT.md) วัดซ้ำได้ด้วย `dart run tool/slip_bench.dart`

## ข้อควรระวัง

- **อ่านสลิป:** ตรวจยอดเงิน วันที่ เวลา และเลขอ้างอิงก่อนบันทึก OCR อาจอ่านคลาดเคลื่อนเมื่อภาพไม่ชัด หรือสลิปแสดงรหัสมาเพียงบางส่วน แอปไม่เดาตัวเลขที่อ่านไม่ได้ให้
- **ความจำอัจฉริยะ:** ข้อมูลที่เรียนรู้ถูกเก็บแยกจากรายการธุรกรรมและผูกกับบัญชีของคุณ (ซิงก์ผ่าน Firestore สำหรับบัญชีสมาชิก) ล้างทั้งหมดได้ในหน้าตั้งค่า
- **โหมด Guest:** กฎเดิมอนุญาตให้อ่านและเขียนข้อมูล Guest โดยไม่ต้องยืนยันตัวตน โหมดนี้เหมาะกับการสาธิตและข้อมูลทดสอบ
- **บัญชีสมาชิก:** ข้อมูล Guest และสมาชิกอยู่คนละพื้นที่ บัญชีอีเมลต้องเปิด Email/Password และใช้ [กฎ Firestore ของโปรเจกต์](./firestore.rules) บน Firebase ที่แอปเชื่อมต่อ

## ผู้พัฒนา

พัฒนาโดย **[thanakorn-official](https://github.com/thanakorn-official)** · [GitHub Repository](https://github.com/thanakorn-official/KeepTang)
