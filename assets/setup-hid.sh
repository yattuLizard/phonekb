#!/system/bin/sh
# Legacy USB setup is deliberately disabled. Do not run as root.
printf '%s\n' 'PhoneKB: legacy USB setup disabled; see docs/usb-backend.md.' >&2
exit 1
