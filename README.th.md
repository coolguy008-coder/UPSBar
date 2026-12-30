# UPSBar: แอปดูสถานะ UPS บนแถบเมนู macOS ใช้ได้กับ UPS ทุกรุ่นที่ NUT รองรับ

[English](README.md) · **ภาษาไทย**

เวอร์ชัน **1.0.0** ([บันทึกการเปลี่ยนแปลง](CHANGELOG.md))

แอป SwiftUI ตัวเล็กที่แสดงสถานะ UPS บนแถบเมนูของ macOS แอปอ่านข้อมูลผ่าน
[Network UPS Tools (NUT)](https://networkupstools.org/) จึงใช้ได้กับ **UPS ทุกรุ่นที่ NUT รองรับ**
รวมถึง UPS ราคาประหยัดหลายรุ่นที่ macOS ไม่รู้จักเอง

แอปนี้เริ่มจากการแก้ปัญหา Zircon PI 1200 ซึ่งต่อ USB แล้วขึ้นเป็นอุปกรณ์ชื่อ `MEC0003` และไม่ขึ้นใน
System Settings แต่ตัวแอปไม่ได้ผูกกับ Zircon เลย Zircon เป็นแค่ UPS ตัวแรกที่ใช้ทดสอบ
และมีไฟล์ตั้งค่า NUT ของรุ่นนี้ให้ดูเป็นตัวอย่าง

<p align="center"><img src="docs/screenshot.png" width="313" alt="แผงข้อมูลบนแถบเมนู แสดงแบตเตอรี่ แรงดันไฟ โหลด เวลาสำรอง อายุแบต และการตั้งค่า"></p>

## ความสามารถ

- ไอคอนบนแถบเมนูเปลี่ยนตามสถานะ: ใช้ไฟบ้าน / ใช้แบต (บอกระดับแบต) / แบตใกล้หมด / ติดต่อ UPS ไม่ได้ และเลือกแสดง % แบตได้
- แผงข้อมูลแสดงยี่ห้อ รุ่น และพิกัด VA/W, % แบต, ไฟเข้า/ไฟออก, ความถี่, โหลด, แรงดันแบต, เวลาสำรอง, สถานะดิบจาก NUT และสถานะเสียงเตือน
- แจ้งเตือนตอนไฟดับ ไฟกลับมา แบตใกล้หมด และตอนติดต่อ UPS ไม่ได้
- เลือกให้ปิด Mac อัตโนมัติเมื่อแบตต่ำได้ มีนับถอยหลัง 60 วินาทีให้กดยกเลิก
- นับอายุแบตเตอรี่เป็นปี/เดือน/วัน แก้วันที่เริ่มใช้ได้ และกดรีเซ็ตได้เมื่อเปลี่ยนแบตใหม่
- ค้นหา UPS จาก upsd ให้เอง ถ้ามีหลายตัวจะมีเมนูให้เลือก
- เลือกภาษาได้: ไทย / English / ตามระบบ
- ตั้งให้เปิดเองตอน login ได้

## หลักการทำงาน

```
UPS ──USB/serial/เครือข่าย──▶ driver ของ NUT ──▶ upsd (127.0.0.1:3493) ──▶ UPSBar.app
```

แอปไม่ได้คุยกับ UPS โดยตรง แต่เชื่อมต่อ `upsd` ที่ `127.0.0.1:3493` ขอรายชื่อด้วย `LIST UPS` แล้วอ่าน
`LIST VAR` ทุก 3 วินาที UPS ตัวไหนที่ `upsc <ชื่อ>@localhost` อ่านได้ ก็จะแสดงในแอปได้

## สิ่งที่ต้องมี

- macOS 14 ขึ้นไป ใช้ได้ทั้ง Mac ชิป Apple Silicon และ Intel แอปแบบ **universal** ที่[หน้า Releases](https://github.com/coolguy008-coder/UPSBar/releases/latest) ใช้ได้กับทั้งสองแบบ
- Xcode Command Line Tools (`xcode-select --install`) ต้องใช้เฉพาะตอนสร้างแอปเอง ไม่ต้องลง Xcode ตัวเต็ม
- [Homebrew](https://brew.sh) และ NUT: `brew install nut`
- UPS ที่ NUT รองรับ ดูได้จาก[รายชื่ออุปกรณ์ที่ NUT รองรับ (HCL)](https://networkupstools.org/stable-hcl.html)

## วิธีติดตั้ง

ทุกอย่างทำงานในสิทธิ์ผู้ใช้ปกติ ไม่ต้องใช้ `sudo` และไม่ได้ใช้ไฟล์ของ root ใน `/opt/homebrew/etc/nut`

### 1. ตั้งค่า UPS ของคุณ

แก้ไฟล์ [`nut/ups.conf`](nut/ups.conf) ตอนนี้ในไฟล์เป็นตัวอย่างของ Zircon ให้เปลี่ยนเป็นส่วนของ UPS
ของคุณ (ชื่อใน `[วงเล็บ]` ตั้งเองได้) ตัวอย่างที่พบบ่อย:

```ini
# UPS แบบ USB HID มาตรฐาน (APC, CyberPower, Eaton ฯลฯ)
[myups]
  driver = usbhid-ups
  port = auto

# UPS ที่ macOS รู้จักอยู่แล้วใน System Settings: อ่านข้อมูลต่อจาก macOS โดยไม่แย่งอุปกรณ์ USB
[myups]
  driver = macosx-ups
  port = auto

# UPS โปรโตคอล Megatec/Q1 (ยี่ห้อทั่วไปหลายยี่ห้อ) เช่น Zircon PI 1200 ที่ใช้ชิป MEC0003
[myups]
  driver = nutdrv_qx
  port = auto
  vendorid = 0001
  productid = 0000
  subdriver = hunnox
  # ...ดูตัวอย่าง Zircon ฉบับเต็มที่ใช้งานได้จริงใน nut/ups.conf
```

ตัวเลือกที่ต้องใส่ของแต่ละ driver ดูได้จาก[เอกสาร driver ของ NUT](https://networkupstools.org/docs/man/index.html#Drivers) และใน HCL
บรรทัด `override.*`, `default.battery.voltage.*` และ `runtimecal` ใส่เฉพาะตอนที่ UPS ไม่ส่งค่าเหล่านั้นมาเอง

### 2. แก้ LaunchAgent ของ driver ให้ตรงกับ UPS

ไฟล์ [`nut/LaunchAgents/io.github.coolguy008-coder.upsbar.driver.plist`](nut/LaunchAgents/io.github.coolguy008-coder.upsbar.driver.plist)
สั่งเปิด `nutdrv_qx -a zircon` ถ้าคุณใช้ driver อื่นหรือตั้งชื่อ UPS เป็นชื่ออื่น ให้แก้สองบรรทัดนี้:

```xml
<string>/opt/homebrew/opt/nut/bin/nutdrv_qx</string>   <!-- driver ของคุณ เช่น .../bin/usbhid-ups -->
<string>-a</string>
<string>zircon</string>                                <!-- ชื่อ [section] ของคุณ -->
```

### 3. ติดตั้งไฟล์ตั้งค่า เปิด NUT และสร้างแอป

ไฟล์ plist ใช้ตัวแปร `$HOME`/`$USER` ซึ่ง `envsubst` จะแทนค่าให้:

```bash
D="$HOME/Library/Application Support/UPSBar"; mkdir -p "$D/nut" "$D/state" ~/Library/Logs/UPSBar
cp nut/*.conf "$D/nut/"; touch "$D/nut/upsd.users"; chmod 600 "$D/nut/upsd.users"; chmod 700 "$D/state"
for f in nut/LaunchAgents/*.plist; do envsubst '$HOME $USER' < "$f" > ~/Library/LaunchAgents/$(basename "$f"); launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/$(basename "$f"); done
./build.sh --install
```

**ไม่อยากสร้างแอปเอง?** ข้ามบรรทัด `./build.sh --install` แล้วดาวน์โหลดไฟล์ **`UPSBar-<version>-universal.zip`** จาก
[release ล่าสุด](https://github.com/coolguy008-coder/UPSBar/releases/latest) ไฟล์นี้ใช้ได้ทั้ง Mac ชิป Apple Silicon และ Intel ส่วนไฟล์ `arm64` และ `x86_64` ในหน้าเดียวกัน
เป็นแอปเดียวกันแต่มีโค้ดของชิปเดียว ไฟล์จึงเล็กกว่า แอปยังไม่ได้ผ่านการรับรองจาก Apple (notarize) ต้องเอาเครื่องหมายกักกัน (quarantine) ออกหนึ่งครั้ง:

```bash
ditto -x -k ~/Downloads/UPSBar-*-universal.zip ~/Applications
xattr -dr com.apple.quarantine ~/Applications/UPSBar.app
open ~/Applications/UPSBar.app
```

ตรวจว่า NUT อ่าน UPS ได้ก่อนไปดูในแอป:

```bash
upsc -l localhost          # ต้องเห็นชื่อ UPS ของคุณ
upsc myups@localhost       # ต้องเห็นค่าต่างๆ ของ UPS
```

ถ้ามีโปรแกรมอื่นใช้พอร์ต 3493 อยู่แล้ว (เช่น `upsd` ตัวเก่า) ให้ปิดก่อน

## ถอนการติดตั้ง

```bash
# 1. ปิดการเปิดแอปเองตอน login (แอปต้องสั่งเอง) แล้วปิดแอป
pkill -x UPSBar; sleep 1
open ~/Applications/UPSBar.app --args --disable-login-item; sleep 3; pkill -x UPSBar

# 2. หยุด NUT และลบ LaunchAgent
launchctl bootout gui/$(id -u)/io.github.coolguy008-coder.upsbar.upsd
launchctl bootout gui/$(id -u)/io.github.coolguy008-coder.upsbar.driver
rm -f ~/Library/LaunchAgents/io.github.coolguy008-coder.upsbar.{driver,upsd}.plist

# 3. ลบแอป ไฟล์ตั้งค่าและสถานะของ NUT, log และค่าที่ตั้งในแอป
rm -rf ~/Applications/UPSBar.app
rm -rf "$HOME/Library/Application Support/UPSBar" ~/Library/Logs/UPSBar
defaults delete io.github.coolguy008-coder.upsbar
```

ถ้าต้องการ:

- สั่ง `brew uninstall nut` ถ้าไม่มีโปรแกรมอื่นในเครื่องใช้ NUT แล้ว
- ลบ UPSBar ออกจาก System Settings → Notifications และ macOS อาจยังเก็บรายการ "UPSBar" ที่ปิดอยู่ไว้ใน
  General → Login Items อีกสักพัก ทั้งสองอย่างไม่มีผลอะไรเมื่อลบแอปไปแล้ว

## ไฟล์และตำแหน่ง

| อะไร | อยู่ที่ไหน |
|---|---|
| ไฟล์ตั้งค่า NUT (ของผู้ใช้) | `~/Library/Application Support/UPSBar/nut/` |
| สถานะ / socket ของ NUT | `~/Library/Application Support/UPSBar/state/` |
| LaunchAgent ของ driver และ upsd | `~/Library/LaunchAgents/io.github.coolguy008-coder.upsbar.{driver,upsd}.plist` |
| Log | `~/Library/Logs/UPSBar/` |
| แอป | `~/Applications/UPSBar.app` |

## คำสั่งที่ใช้บ่อย

```bash
./build.sh --install          # สร้างและติดตั้งแอปใหม่ (สำหรับชิปของเครื่องนี้)
./build.sh --arch universal   # เลือกชิป: arm64, x86_64 หรือ universal (รวม Apple Silicon กับ Intel ในแอปเดียว)
./build.sh --arch x86_64 --zip   # สร้างไฟล์ build/UPSBar-<version>-<arch>.zip ไว้แนบ release ด้วย (แอปของชิปที่ไม่ตรงกับเครื่องจะเก็บไว้เฉพาะ zip)
swift tools/make-icon.swift   # สร้างไอคอน Resources/AppIcon.icns ใหม่ (+ AppIcon.png ไว้ดูตัวอย่าง)
upsc myups@localhost          # ดูค่าทั้งหมดของ UPS
launchctl kickstart -k gui/$(id -u)/io.github.coolguy008-coder.upsbar.driver   # เริ่ม driver ใหม่ (หลังแก้ ups.conf)
launchctl bootout gui/$(id -u)/io.github.coolguy008-coder.upsbar.driver; launchctl bootout gui/$(id -u)/io.github.coolguy008-coder.upsbar.upsd   # หยุด NUT
open ~/Applications/UPSBar.app --args --enable-login-item   # เปิด "เปิดแอปเมื่อเข้าสู่ระบบ" จาก Terminal
```

## หมายเหตุ

- **เวลาสำรอง:** ถ้า driver ส่ง `battery.runtime` มา แอปจะแสดงค่านั้นเป็น "เวลาสำรองที่เหลือ" ถ้าไม่ส่งมาและตั้ง
  `runtimecal` ไว้ แอปจะคำนวณค่าประมาณเองเป็น "เวลาสำรอง (ประมาณ)"
- **ปิดเครื่องอัตโนมัติ** ปิดไว้เป็นค่าเริ่มต้น ถ้าเปิดใช้ แอปจะเริ่มนับถอยหลัง 60 วินาที (กดยกเลิกได้) เมื่อใช้แบตอยู่และ
  UPS แจ้ง `LB` หรือแบตเหลือไม่เกินค่าที่ตั้งไว้ ครั้งแรกที่ทำงาน macOS จะขอสิทธิ์ให้แอปควบคุม "System Events"
- ตอนนี้รองรับเฉพาะ `127.0.0.1:3493` ถ้าใครอยากเพิ่มการดู NUT server เครื่องอื่นผ่านเครือข่าย ยินดีรับ PR

### รุ่นที่ทดสอบแล้ว: Zircon PI 1200 (MEC0003, USB `0001:0000`)

- Driver: `nutdrv_qx` กับ `subdriver = hunnox`, `langid_fix = 0x0409`, `novendor`, `noscanlangid`, `norating`
- แบต 24 V (12 V สองลูก): `default.battery.voltage.high/low = 27.4 / 20.8`
- ชิปไม่ส่งยี่ห้อ/รุ่นมา จึงกำหนดยี่ห้อ รุ่น และพิกัดเองด้วยบรรทัด `override.*`
- `runtimecal = 160,100,420,50` เป็น**ค่าประมาณ** อ้างอิงจาก UPS 1200 VA ที่ใช้แบต 12 V/7 Ah สองลูก
  ไม่ได้วัดจากเครื่องจริง ถ้าจะปรับให้แม่น ให้ถอดปลั๊กตอนโหลดคงที่จนขึ้น `LB` จดเวลาเป็นวินาทีกับค่า `ups.load`
  แล้วแก้ค่าสองชุดนี้

ถ้าคุณใช้กับ UPS รุ่นอื่นได้ ช่วยส่ง PR พร้อมส่วนตั้งค่าใน `ups.conf` ของรุ่นนั้นมาด้วยนะครับ

## เวอร์ชัน

เลขเวอร์ชันเก็บไว้ในไฟล์ [`VERSION`](VERSION) ตอนสร้างแอป `build.sh` จะใส่เลขนี้เป็น `CFBundleShortVersionString`
และใช้จำนวน commit ใน git เป็นเลข build แอปแสดงเลขนี้ที่ท้ายแผงข้อมูล เช่น "UPSBar 1.0.0 (5)"
เวลาออกเวอร์ชันใหม่ ให้แก้ `VERSION` เพิ่มรายการใน [`CHANGELOG.md`](CHANGELOG.md) แล้ว commit และติด tag `vX.Y.Z`

## ร่วมพัฒนา

ยินดีรับ issue และ pull request โค้ดเป็น Swift ล้วน ไม่มี dependency:

- `Sources/NUTClient.swift`: client ตัวเล็กสำหรับโปรโตคอล NUT (`LIST UPS`, `LIST VAR`)
- `Sources/UPSMonitor.swift`: การดึงข้อมูล สถานะ การแจ้งเตือน การปิดเครื่องอัตโนมัติ และอายุแบต
- `Sources/UPSBarApp.swift`: หน้าตาแผงบนแถบเมนู
- `Sources/Localization.swift`: ข้อความไทย/อังกฤษ ผ่าน `tr("ไทย", "English")`

## สัญญาอนุญาต (License)

[MIT](LICENSE) ส่วน NUT เป็นโปรเจกต์แยกที่ใช้สัญญาอนุญาตของตัวเอง (GPL-2.0+) UPSBar แค่คุยกับ NUT ผ่านโปรโตคอลเครือข่าย ไม่ได้รวมโค้ดของ NUT ไว้
