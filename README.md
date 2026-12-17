# PhoneKB

Turn your Android phone into a keyboard + trackpad. This fork is developing a safer USB backend.

> **Development branch:** USB is temporarily disabled. Bluetooth is retained. Do not grant the app root or install the historical upstream APK. See [USB backend roadmap](docs/usb-backend.md).

## Features

- **Ortholinear keyboard** — full QWERTY grid layout, F-keys, modifiers, arrows, nav keys
- **Trackpad** — swipe to move cursor, tap for left click, two-finger swipe for scroll
- **L/M/R click buttons** below trackpad
- **Text blast** — type into the text field and hit Send to output a string as keystrokes
- **Side swap** — tap ⇄ to move trackpad between left/right side
- **Landscape-only**, fullscreen, immersive
- Lightweight APK, zero dependencies

## Requirements

- Android 9 or newer (Bluetooth HID availability depends on the device).
- No app root permission required for Bluetooth.
- USB: pending a verified backend and device capability checks. Keep SELinux Enforcing.

## How it works

Bluetooth uses separate Report IDs for keyboard and mouse in the existing combined HID descriptor. The legacy USB implementation is disabled because it changed the system USB configuration without reliable ownership or restoration, and exposed HID device permissions.

## Build

```bash
# Requires Android SDK (build-tools + a platform android-34 or newer).
# build.sh auto-detects the newest installed build-tools/platform; pin with
# BUILD_TOOLS_VERSION / COMPILE_SDK if you need a specific pair.
bash build.sh
# Output: build/PhoneKB.apk
```

## Test

Pure (framework-independent) logic — the HID keymap, modifier bitmask, and
mouse-delta clamping in `com.phonekb.HidMap` — has JUnit tests that run on a
plain JDK with no Android SDK, emulator, or device:

```bash
bash run-tests.sh
```

This fetches JUnit 4 into `.testlibs/` (gitignored) on first run. UI / Activity
/ Bluetooth code is not covered — that would need an instrumented device test,
which isn't part of this suite.

## CI

`.github/workflows/ci.yml` runs the unit tests and builds a debug APK on every
push and pull request (uploaded as a build artifact). This is the first
environment that compiles the app from source in CI.

## Install (development build)

```bash
adb install build/PhoneKB.apk
```

Use the APK built from this source tree or the corresponding CI artifact. It is a debug-signed development build, not a production release. A different signing key may require uninstalling an earlier build first; doing so deletes its app data.

## USB preflight (read-only)

See [USB backend roadmap and commands](docs/usb-backend.md). This probe is separate from the Android app and does not change USB state.

## License

MIT
