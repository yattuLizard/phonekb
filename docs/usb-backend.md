# USB preflight

Run on the phone with SELinux Enforcing. Do not grant PhoneKB root.

```sh
su -c 'sh -s' < scripts/probe-usb.sh
```

Disconnect the USB cable before testing HID function creation:

```sh
su -c 'sh -s -- --test-unbound' < scripts/test-hid-unbound.sh
```

The second script creates and removes a temporary unbound ConfigFS gadget. It does not bind a UDC, modify existing gadgets, or send input. Stop if cleanup fails.

## Bound test (CPH2653)

From Termux, with USB unplugged and the stock gadget in ADB-only mode:

```sh
su -c 'sh -s -- --test-bind' < scripts/test-hid-bind.sh
```

Connect the test PC when prompted. The test sends no HID reports. USB ADB is temporarily unavailable; do not run over USB ADB or change USB modes during the test. The test restores the original binding on exit (90 polling iterations maximum). If restoration or cleanup fails, unplug and reboot. The private test VID/PID 1209:0001 is not for release.

USB input remains disabled in this build.
