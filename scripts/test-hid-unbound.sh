#!/system/bin/sh
printf '%s\n' 'Disabled: gadget removal can corrupt the Android USB device registry. Use test-hid-bind.sh after a reboot.' >&2
exit 1
