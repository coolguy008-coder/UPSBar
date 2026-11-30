# Zircon UPS — menu bar app for macOS

The UPS's chip (`MEC0003`, USB `0001:0000`) isn't a standard HID UPS, so macOS can't use it.
NUT (`nutdrv_qx`, subdriver `hunnox`) reads it instead, and this app shows NUT's data in the menu bar.

## Other UPS models
The app has no UPS hard-coded: it asks upsd (`127.0.0.1:3493`) for `LIST UPS` and shows the first one,
or the one picked in the panel when there are several. Any UPS that NUT supports works. Change `ups.conf`
to that UPS's driver and drop the `override.*` / `runtimecal` lines if the UPS reports those itself.
For a standard USB HID UPS that macOS already recognises, use NUT's `macosx-ups` driver.

## Pieces
| What | Where |
|---|---|
| NUT config (user-owned) | `~/Library/Application Support/ZirconUPS/nut/` |
| Driver + upsd launch agents | `~/Library/LaunchAgents/local.zirconups.{driver,upsd}.plist` |
| Logs | `~/Library/Logs/ZirconUPS/` |
| App | `~/Applications/ZirconUPS.app` (source in `Sources/`) |

The old root-owned files in `/opt/homebrew/etc/nut` aren't used.

## Setup on a new Mac
Requires `brew install nut`. The plists in `nut/LaunchAgents/` use `$HOME`/`$USER` placeholders, which `envsubst` fills in:
```bash
D="$HOME/Library/Application Support/ZirconUPS"; mkdir -p "$D/nut" "$D/state" ~/Library/Logs/ZirconUPS
cp nut/*.conf "$D/nut/"; touch "$D/nut/upsd.users"; chmod 600 "$D/nut/upsd.users"; chmod 700 "$D/state"
for f in nut/LaunchAgents/*.plist; do envsubst '$HOME $USER' < "$f" > ~/Library/LaunchAgents/$(basename "$f"); launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/$(basename "$f"); done
./build.sh --install
```

## Commands
```bash
./build.sh --install          # rebuild and reinstall the app
swift tools/make-icon.swift   # regenerate Resources/AppIcon.icns (+ AppIcon.png preview)
upsc zircon@localhost         # dump all UPS variables
launchctl kickstart -k gui/$(id -u)/local.zirconups.driver   # restart driver
launchctl bootout gui/$(id -u)/local.zirconups.driver; launchctl bootout gui/$(id -u)/local.zirconups.upsd   # stop NUT
```

## Notes
- Battery pack is 24 V (2 × 12 V); `default.battery.voltage.high/low` in `ups.conf` are set to 27.4 / 20.8 V.
- Runtime: `runtimecal = 160,100,420,50` in `ups.conf` is an **estimate** (from a comparable 1200VA/2×7Ah unit), not measured.
  NUT only publishes `battery.runtime` while on battery. On mains, the app works out the same power-law estimate from
  `driver.parameter.runtimecal` and shows "เวลาสำรอง (ประมาณ)". To calibrate: run on battery at a steady load until LB,
  note seconds and `ups.load`, then update the two points.
- Auto-shutdown is off by default. When on, it starts a 60-second countdown (you can cancel it) while on battery and either LB is set or the charge is at or below the threshold. The first time it runs, macOS asks permission for the app to control "System Events".
