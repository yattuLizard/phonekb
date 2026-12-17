#!/system/bin/sh
# PhoneKB USB preflight. Read-only; no USB state changes, no permission changes.
# Run explicitly from a trusted shell. Root is optional but may expose more fields.

show_file() {
    printf '%s: ' "$1"
    if [ -r "$2" ]; then
        cat "$2" 2>/dev/null || printf '%s\n' '(read failed)'
    else
        printf '%s\n' '(unavailable)'
    fi
}

printf '%s\n' '=== PhoneKB USB preflight v1 ==='
printf 'Effective UID: '; id -u
printf 'Kernel: '; uname -r
printf 'SELinux: '; getenforce 2>/dev/null || printf '%s\n' '(unavailable)'
for prop in ro.product.model ro.build.version.release ro.build.version.sdk sys.usb.config sys.usb.state sys.usb.configfs; do
    printf '%s: ' "$prop"
    getprop "$prop" 2>/dev/null || printf '%s\n' '(unavailable)'
done

printf '\n%s\n' '=== Kernel configuration ==='
if [ -r /proc/config.gz ] && command -v zcat >/dev/null 2>&1; then
    zcat /proc/config.gz 2>/dev/null | grep -E '^(# )?CONFIG_(CONFIGFS_FS|USB_GADGET|USB_LIBCOMPOSITE|USB_CONFIGFS|USB_CONFIGFS_F_HID|USB_F_HID|USB_DWC3|USB_DWC3_GADGET|USB_DWC3_DUAL_ROLE)(=| is not set)' || printf '%s\n' '(no matching options or config unreadable)'
else
    printf '%s\n' '(/proc/config.gz unavailable; kernel support remains unknown)'
fi

printf '\n%s\n' '=== USB device controllers ==='
found=0
for udc in /sys/class/udc/*; do
    [ -d "$udc" ] || continue
    found=1
    printf 'UDC: %s\n' "${udc##*/}"
    show_file state "$udc/state"
    show_file current_speed "$udc/current_speed"
    show_file maximum_speed "$udc/maximum_speed"
done
[ "$found" -eq 1 ] || printf '%s\n' '(no visible UDC)'

printf '\n%s\n' '=== ConfigFS gadget layout ==='
found=0
for base in /config /sys/kernel/config; do
    [ -d "$base/usb_gadget" ] || continue
    for gadget in "$base"/usb_gadget/*; do
        [ -d "$gadget" ] || continue
        found=1
        printf '\nGadget: %s\n' "$gadget"
        show_file bound_udc "$gadget/UDC"
        for fn in "$gadget"/functions/*; do
            [ -d "$fn" ] || continue
            printf 'Function: %s\n' "${fn##*/}"
            case "${fn##*/}" in
                hid.*)
                    for attr in protocol subclass report_length dev; do
                        show_file "$attr" "$fn/$attr"
                    done
                    ;;
            esac
        done
        for cfg in "$gadget"/configs/*; do
            [ -d "$cfg" ] || continue
            printf 'Config: %s\n' "${cfg##*/}"
            for link in "$cfg"/*; do
                [ -L "$link" ] || continue
                printf '  %s -> ' "${link##*/}"
                readlink "$link" 2>/dev/null || printf '%s\n' '(unavailable)'
            done
        done
    done
done
[ "$found" -eq 1 ] || printf '%s\n' '(no visible gadget; missing or access denied)'

printf '\n%s\n' '=== HID device nodes ==='
found=0
for node in /dev/hidg*; do
    [ -c "$node" ] || continue
    found=1
    ls -ldZ "$node" 2>/dev/null || ls -ld "$node" 2>/dev/null || printf '%s\n' '(unavailable)'
done
[ "$found" -eq 1 ] || printf '%s\n' '(no visible HID character devices)'
printf '\n%s\n' '=== End (read-only) ==='
