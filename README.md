# UPSBar: a macOS menu bar monitor for any NUT-supported UPS

**English** · [ภาษาไทย](README.th.md)

Version **1.0.0** ([changelog](CHANGELOG.md))

A small SwiftUI menu bar app that shows your UPS status on macOS. It reads data from
[Network UPS Tools (NUT)](https://networkupstools.org/), so it works with **any UPS that NUT supports**,
including the many cheap UPS units that macOS doesn't recognise on its own.

It started as a fix for a Zircon PI 1200, which shows up over USB as `MEC0003` and never appears in
System Settings. Nothing in the app is specific to Zircon. Zircon is just the UPS it was first tested
with, and its NUT config is included as an example.

<p align="center"><img src="docs/screenshot.png" width="313" alt="Menu bar panel showing battery, voltages, load, runtime, battery age and settings"></p>

## Features

- Menu bar icon that changes with the UPS state (mains, on battery with charge level, low battery, unreachable), with an optional battery %
- Panel with make/model and VA/W rating, battery charge, input/output voltage, frequency, load, battery voltage, runtime, raw NUT status and beeper state
- Notifications when power fails, comes back, the battery runs low, or the UPS can't be reached
- Optional automatic Mac shutdown at low battery, with a 60-second countdown you can cancel
- Battery age (years/months/days) with an editable install date and a reset for battery swaps
- Finds UPS units through upsd automatically and shows a picker when there are several
- Thai / English / follow-system UI language
- Open at login

## How it works

```
UPS ──USB/serial/net──▶ NUT driver ──▶ upsd (127.0.0.1:3493) ──▶ UPSBar.app
```

The app never talks to the UPS directly. It connects to `upsd` on `127.0.0.1:3493`, asks `LIST UPS`, and
polls `LIST VAR` every 3 seconds. Any device that `upsc <name>@localhost` can read will show up in the app.

## Requirements

- macOS 14 or later, on Apple Silicon or Intel. The prebuilt **universal** app on the [Releases page](https://github.com/coolguy008-coder/UPSBar/releases/latest) runs on both.
- Xcode Command Line Tools (`xcode-select --install`), only if you build the app yourself. Full Xcode isn't needed.
- [Homebrew](https://brew.sh) and NUT: `brew install nut`
- A UPS supported by NUT. See the [NUT hardware compatibility list](https://networkupstools.org/stable-hcl.html).

## Setup

Everything runs as your own user. No `sudo` and no root-owned files in `/opt/homebrew/etc/nut` are involved.

### 1. Configure your UPS

Edit [`nut/ups.conf`](nut/ups.conf). It currently holds the Zircon example. Replace the section with one
for your UPS (the `[name]` is up to you). Some common cases:

```ini
# Standard USB HID UPS (APC, CyberPower, Eaton, ...)
[myups]
  driver = usbhid-ups
  port = auto

# A UPS macOS already recognises in System Settings: read it via macOS instead of claiming the USB device
[myups]
  driver = macosx-ups
  port = auto

# Megatec/Q1-protocol UPS (many generic brands), e.g. the Zircon PI 1200 / MEC0003 chip
[myups]
  driver = nutdrv_qx
  port = auto
  vendorid = 0001
  productid = 0000
  subdriver = hunnox
  # ...see nut/ups.conf for the full working Zircon section
```

See the [NUT driver docs](https://networkupstools.org/docs/man/index.html#Drivers) and the HCL for the right options for your driver.
The `override.*`, `default.battery.voltage.*` and `runtimecal` lines are only needed when the UPS doesn't
report those values itself.

### 2. Point the driver LaunchAgent at your UPS

[`nut/LaunchAgents/io.github.coolguy008-coder.upsbar.driver.plist`](nut/LaunchAgents/io.github.coolguy008-coder.upsbar.driver.plist) starts
`nutdrv_qx -a zircon`. If you used another driver or section name, change these two lines:

```xml
<string>/opt/homebrew/opt/nut/bin/nutdrv_qx</string>   <!-- your driver, e.g. .../bin/usbhid-ups -->
<string>-a</string>
<string>zircon</string>                                <!-- your [section] name -->
```

### 3. Install NUT config, start NUT, build the app

The plists use `$HOME`/`$USER` placeholders, which `envsubst` fills in:

```bash
D="$HOME/Library/Application Support/UPSBar"; mkdir -p "$D/nut" "$D/state" ~/Library/Logs/UPSBar
cp nut/*.conf "$D/nut/"; touch "$D/nut/upsd.users"; chmod 600 "$D/nut/upsd.users"; chmod 700 "$D/state"
for f in nut/LaunchAgents/*.plist; do envsubst '$HOME $USER' < "$f" > ~/Library/LaunchAgents/$(basename "$f"); launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/$(basename "$f"); done
./build.sh --install
```

**Prefer not to build?** Skip `./build.sh --install` and download **`UPSBar-<version>-universal.zip`** from the
[latest release](https://github.com/coolguy008-coder/UPSBar/releases/latest). It runs on both Apple Silicon and Intel Macs. The `arm64` and `x86_64` zips there are
smaller single-chip builds of the same app. The app isn't notarized, so clear the quarantine flag once:

```bash
ditto -x -k ~/Downloads/UPSBar-*-universal.zip ~/Applications
xattr -dr com.apple.quarantine ~/Applications/UPSBar.app
open ~/Applications/UPSBar.app
```

Check NUT before looking at the app:

```bash
upsc -l localhost          # should list your UPS name
upsc myups@localhost       # should dump its variables
```

If something is already listening on port 3493 (an older `upsd`, for example), stop it first.

## Uninstall

```bash
# 1. Turn off open-at-login (the app has to do this itself), then quit it
pkill -x UPSBar; sleep 1
open ~/Applications/UPSBar.app --args --disable-login-item; sleep 3; pkill -x UPSBar

# 2. Stop NUT and remove its LaunchAgents
launchctl bootout gui/$(id -u)/io.github.coolguy008-coder.upsbar.upsd
launchctl bootout gui/$(id -u)/io.github.coolguy008-coder.upsbar.driver
rm -f ~/Library/LaunchAgents/io.github.coolguy008-coder.upsbar.{driver,upsd}.plist

# 3. Remove the app, its NUT config/state, logs and settings
rm -rf ~/Applications/UPSBar.app
rm -rf "$HOME/Library/Application Support/UPSBar" ~/Library/Logs/UPSBar
defaults delete io.github.coolguy008-coder.upsbar
```

Optional:

- `brew uninstall nut` if nothing else on your Mac uses NUT
- Remove UPSBar under System Settings → Notifications. macOS may also keep a disabled "UPSBar" entry under
  General → Login Items for a while. Neither does anything once the app is gone.

## Files and locations

| What | Where |
|---|---|
| NUT config (user-owned) | `~/Library/Application Support/UPSBar/nut/` |
| NUT state / sockets | `~/Library/Application Support/UPSBar/state/` |
| Driver + upsd LaunchAgents | `~/Library/LaunchAgents/io.github.coolguy008-coder.upsbar.{driver,upsd}.plist` |
| Logs | `~/Library/Logs/UPSBar/` |
| App | `~/Applications/UPSBar.app` |

## Commands

```bash
./build.sh --install          # rebuild and reinstall the app (for this Mac's architecture)
./build.sh --arch universal   # build for arm64, x86_64 or universal (Apple Silicon + Intel in one app)
./build.sh --arch x86_64 --zip   # also write build/UPSBar-<version>-<arch>.zip for a release (an app for the other chip is kept only as the zip)
swift tools/make-icon.swift   # regenerate Resources/AppIcon.icns (+ AppIcon.png preview)
upsc myups@localhost          # dump all UPS variables
launchctl kickstart -k gui/$(id -u)/io.github.coolguy008-coder.upsbar.driver   # restart the driver (after editing ups.conf)
launchctl bootout gui/$(id -u)/io.github.coolguy008-coder.upsbar.driver; launchctl bootout gui/$(id -u)/io.github.coolguy008-coder.upsbar.upsd   # stop NUT
open ~/Applications/UPSBar.app --args --enable-login-item   # turn on open-at-login from the shell
```

## Notes

- **Runtime.** The app shows NUT's `battery.runtime` ("Runtime left") when the driver reports it. If the
  driver doesn't, and `runtimecal` is set, the app shows its own power-law estimate ("Runtime (est.)").
- **Auto-shutdown** is off by default. When on, it starts a 60-second countdown (you can cancel it) while on
  battery and either the UPS sets `LB` or the charge is at or below your threshold. The first time it runs,
  macOS asks permission for the app to control "System Events".
- Only `127.0.0.1:3493` is supported for now. Monitoring a remote NUT server would be a welcome contribution.

### Tested hardware: Zircon PI 1200 (MEC0003, USB `0001:0000`)

- Driver: `nutdrv_qx` with `subdriver = hunnox`, `langid_fix = 0x0409`, `novendor`, `noscanlangid`, `norating`
- 24 V battery pack (2 × 12 V): `default.battery.voltage.high/low = 27.4 / 20.8`
- The chip reports no identity, so make/model/rating come from `override.*` lines
- `runtimecal = 160,100,420,50` is an **estimate** based on a comparable 1200 VA unit with 2 × 12 V/7 Ah batteries,
  not a measurement. To calibrate, run on battery at a steady load until `LB`, note the seconds and `ups.load`, then
  update the two points.

If you get another UPS working, please open a PR with its `ups.conf` section.

## Versioning

The version lives in [`VERSION`](VERSION). `build.sh` writes it into the app as `CFBundleShortVersionString`,
with the git commit count as the build number. The panel footer shows it, for example "UPSBar 1.0.0 (5)".
To release, bump `VERSION`, add a [`CHANGELOG.md`](CHANGELOG.md) entry, commit, and tag `vX.Y.Z`.

## Contributing

Issues and pull requests are welcome. The code is plain Swift with no dependencies:

- `Sources/NUTClient.swift`: tiny NUT protocol client (`LIST UPS`, `LIST VAR`)
- `Sources/UPSMonitor.swift`: polling, state, notifications, auto-shutdown, battery age
- `Sources/UPSBarApp.swift`: menu bar UI
- `Sources/Localization.swift`: Thai/English strings via `tr("ไทย", "English")`

## License

[MIT](LICENSE). NUT is a separate project under its own licence (GPL-2.0+). UPSBar only talks to it over the network protocol and doesn't include its code.
