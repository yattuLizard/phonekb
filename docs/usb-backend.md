# USB preflight

Run on CPH2653 with SELinux Enforcing. Do not grant PhoneKB root.

```sh
su -c 'sh -s' < scripts/probe-usb.sh
```

## Enumeration test

Unplug USB. Turn off USB debugging and wireless debugging in Settings. Use the default USB mode with no data transfer. Run from Termux:

```sh
su -c 'sh -s -- --test-bind' < scripts/test-hid-bind.sh
```

For MIDI-only mode, use the temporary suspension option:

```sh
su -c 'sh -s -- --test-bind-midi' < scripts/test-hid-bind.sh
```

This option requests USB mode `none` and restores `midi` after unbinding. The test requires the stock gadgets to be unbound and Android USB to be idle. It reuses the test gadget if present. Connect the test PC when prompted. No HID reports are sent. Do not change USB modes during the test.

Unplug USB after the test and restore debugging settings if needed. If unbinding fails, reboot first. The test gadget is retained until reboot; do not remove it manually. VID/PID 1209:0001 is for private testing only.

USB input remains disabled in this build.
