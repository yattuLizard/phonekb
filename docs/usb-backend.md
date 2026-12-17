# Safe USB backend roadmap

Status: preflight only. USB input is intentionally disabled in this branch. The existing Bluetooth path is retained, not newly validated on a physical device.

## Phase 0: device capability evidence

Run the read-only probe with SELinux Enforcing. It does not create a gadget, change properties, unbind a UDC, modify permissions, or grant the app root. It prints only selected USB/kernel metadata, gadget layout and HID node permissions; review the output before sharing. No serial numbers, full system logs or app files are requested.

From a checked-out copy of this branch on a PC with ADB and root authorization for the shell:
```sh
adb shell -T 'su -c "sh -s"' < scripts/probe-usb.sh
```

Or run in Termux from the repository directory:
```sh
su -c 'sh -s' < scripts/probe-usb.sh
```
The Termux/ADB shell needs explicit root authorization for complete results. PhoneKB itself does not. If the command is denied, do not weaken SELinux to make the probe succeed. Missing config or an empty HID device list is not proof that HID is unsupported.

Target: OnePlus 13 with Android 15 / KernelSU and the installed kernel. Record configfs layout, HID config options, UDC state and the existing function layout before any write operation. No device-specific assumption about g1, b.1, f1, f3 or hidg0 is permitted.

## Phase 1: isolated USB ownership

- Design a KernelSU-managed helper with a narrowly scoped SELinux policy, explicit start/stop, single-client authenticated IPC and no arbitrary shell-command interface.
- Determine how the vendor USB Gadget HAL/init owns the current gadget. Do not blindly fight the HAL or disable sys.usb.configfs. Refuse unsupported layouts.
- Serialize configuration changes; capture the original configuration and binding before mutation, verify every step and rollback on errors, disconnect and session end. Add crash/reboot recovery before claiming restoration works.
- Only access HID nodes verified to belong to the helper's own functions. Never grant world write access.
- App stays unprivileged; no root prompt on launch, no direct device access, no INTERNET permission.
- Investigate separate USB keyboard and mouse HID functions. The keyboard should use subclass 1/protocol 1 and an 8-byte boot report without a Report ID; the mouse must use its own descriptor. Verify host protocol negotiation and endpoint support; do not claim UEFI compatibility from descriptor inspection alone.
- Keep Bluetooth's existing combined report IDs separate from USB encoding; add report tests and failure tests before enabling USB again.
- Handle all-keys-up/buttons-up, timeouts, disconnect, client death, and explicit local user consent. No automatic input on connection.

## Verification gates

1. Device probe collected with Enforcing; no kernel/USB changes during probe.
2. Host-side tests for report encoding and failure/rollback paths.
3. Android build and manifest/asset inspection; no legacy root script execution or unrestricted IPC.
4. On-device test on the target: enable/disable, reconnect, MTP/ADB preservation or explicit documented temporary suspension, recovery from process death/reboot; test SELinux denials.
5. Actual UEFI setup, OS installer and Windows/Linux tests. Verify JIS/US mappings independently.
6. Build from source in CI; publish signed artifacts and SHA-256; separate debug signing from any trusted release key.

Do not install the old APK from the upstream repository. This branch is not a USB-capable release; no KernelSU module or SELinux policy is shipped until device evidence is available.
