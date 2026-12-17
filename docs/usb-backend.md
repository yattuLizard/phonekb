# USB preflight

Run on the phone with SELinux Enforcing. Do not grant PhoneKB root.

```sh
su -c 'sh -s' < scripts/probe-usb.sh
```

## Enumeration test (CPH2653)

Reboot first. With USB unplugged and the stock gadget in ADB-only mode, run from Termux:

```sh
su -c 'sh -s -- --test-bind' < scripts/test-hid-bind.sh
```

Connect the test PC when prompted. No HID reports are sent. USB ADB is temporarily unavailable. Do not change USB modes during the test. The original binding is restored on exit where possible (90 polling iterations maximum).

The test retains its gadget unbound until reboot to avoid the Android USB device registry collision observed after gadget removal. Do not remove the gadget manually. One test per boot. If restoration fails, unplug USB and reboot. VID/PID 1209:0001 is for private testing only.

USB input remains disabled in this build.
