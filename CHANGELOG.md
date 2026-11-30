# Changelog

This project uses [Semantic Versioning](https://semver.org/). The current version is in [`VERSION`](VERSION).

## [1.0.0] - 2026-11-30

First public release.

- Menu bar app that reads any UPS through NUT's `upsd` (`127.0.0.1:3493`), with an icon that follows the UPS state and an optional battery %
- Panel showing make/model, VA/W rating, battery charge, input/output voltage, frequency, load, battery voltage, runtime, raw status and beeper
- Runtime from NUT's `battery.runtime`, or an estimate from the driver's `runtimecal` when NUT doesn't report it
- Notifications for power failure, power restored, low battery and UPS not reachable
- Optional Mac shutdown at low battery, with a 60-second cancellable countdown
- Battery age with an editable install date and a reset for battery swaps
- Finds UPS units through `LIST UPS`, with a picker when there are several
- Thai / English / System language
- Open at login
- User-level NUT config and LaunchAgents (no `sudo`), with a working example for the Zircon PI 1200 (MEC0003)
- Runs on Apple Silicon and Intel. The release has a **universal** app (both chips in one, recommended) plus
  smaller single-chip `arm64` and `x86_64` builds
- `build.sh --arch arm64|x86_64|universal` builds for either chip or both, and `--zip` packages a release file

[1.0.0]: https://github.com/coolguy008-coder/UPSBar/releases/tag/v1.0.0
