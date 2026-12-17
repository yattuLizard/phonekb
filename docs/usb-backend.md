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

USB input remains disabled in this build.
