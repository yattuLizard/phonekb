#!/system/bin/sh
set -eu

fail() { printf '%s\n' "$*" >&2; exit 1; }

[ "$#" -eq 1 ] && [ "$1" = --test-bind ] || fail 'Usage: sh test-hid-bind.sh --test-bind'
[ "$(id -u)" = 0 ] || fail 'Root required'
[ "$(getenforce)" = Enforcing ] || fail 'SELinux must be Enforcing'
[ "$(getprop ro.product.model)" = CPH2653 ] || fail 'Unsupported test device'
base=/config/usb_gadget
stock=$base/g1
g=$base/phonekb-bind-test
udc=a600000.dwc3
state=/sys/class/udc/$udc/state
k=$g/functions/hid.keyboard
m=$g/functions/hid.mouse
c=$g/configs/c.1
handoff=0

stock_matches() {
    [ "$(getprop sys.usb.config)" = adb ] &&
    [ "$(getprop sys.usb.state)" = adb ] &&
    [ "$(getprop sys.usb.configfs)" = 1 ] &&
    [ -d "$stock/configs/b.1" ] &&
    [ -L "$stock/configs/b.1/f1" ] &&
    target=$(readlink -f "$stock/configs/b.1/f1") &&
    adb_fn=$(readlink -f "$stock/functions/ffs.adb") &&
    [ "$target" = "$adb_fn" ] || return 1
    for cfg in "$stock"/configs/*; do
        [ -d "$cfg" ] || continue
        [ "$cfg" = "$stock/configs/b.1" ] || return 1
    done
    for link in "$stock/configs/b.1"/*; do
        [ -L "$link" ] || continue
        [ "$link" = "$stock/configs/b.1/f1" ] || return 1
    done
}

others_unbound() {
    for path in "$base"/*; do
        [ -d "$path" ] || continue
        case "$path" in "$stock"|"$g") continue ;; esac
        owner=$(cat "$path/UDC") || return 1
        [ -z "$owner" ] || return 1
    done
}

baseline() {
    stock_matches && others_unbound &&
    [ "$(cat "$stock/UDC")" = "$udc" ] &&
    [ "$(cat "$state")" = 'not attached' ]
}

cleanup() {
    rc=$?
    trap - 0 HUP INT TERM
    set +e
    safe=1
    if ! owner=$(cat "$g/UDC"); then
        safe=0
    elif [ -n "$owner" ]; then
        if [ "$owner" = "$udc" ] && [ "$handoff" = 1 ]; then
            printf '\n' > "$g/UDC" || safe=0
            owner=$(cat "$g/UDC") || safe=0
            [ -z "$owner" ] || safe=0
        else
            safe=0
        fi
    fi

    if [ "$handoff" = 1 ]; then
        restored=0
        if [ "$safe" = 1 ] && stock_matches && others_unbound &&
            current=$(cat "$stock/UDC"); then
            if [ -z "$current" ]; then
                printf '%s\n' "$udc" > "$stock/UDC"
            fi
            if [ "$(cat "$stock/UDC")" = "$udc" ] && stock_matches; then
                restored=1
            fi
        fi
        if [ "$restored" = 1 ]; then
            printf '%s\n' 'ADB binding restore: OK'
        else
            printf '%s\n' 'ERROR: ADB binding restore not verified; unplug USB and reboot' >&2
            rc=1
        fi
    fi

    if [ "$safe" = 1 ]; then
        printf '%s\n' 'Test gadget retained (unbound) until reboot'
    else
        printf '%s\n' 'ERROR: test gadget state not verified; unplug USB and reboot' >&2
        rc=1
    fi
    exit "$rc"
}

baseline || fail 'USB layout changed or cable attached; run probe-usb.sh'
[ ! -e "$g" ] || fail 'Test already attempted this boot; unplug USB and reboot'
[ -d "$base/g2" ] || fail 'Unexpected gadget layout'
for path in "$base"/*; do
    [ -d "$path" ] || continue
    case "$path" in "$stock"|"$base/g2") ;; *) fail 'Unexpected gadget layout' ;; esac
done
[ -d /sys/class/android_usb/android0 ] &&
[ -d /sys/class/android_usb/android1 ] || fail 'USB device registry inconsistent; reboot'
for path in /sys/class/android_usb/android[0-9]*; do
    case "$path" in
        /sys/class/android_usb/android0|/sys/class/android_usb/android1) ;;
        *) fail 'Unexpected Android USB device; reboot' ;;
    esac
done

# Do not remove the top-level gadget: android_device_destroy can leave a stale sysfs entry.
mkdir "$g" || fail 'Gadget creation failed; unplug USB and reboot'
trap cleanup 0
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM
owner=$(cat "$g/UDC") || fail 'Cannot read UDC'
[ -z "$owner" ] || fail 'Unexpected UDC binding'
[ -d /sys/class/android_usb/android2 ] || fail 'USB device registration not verified'

# pid.codes private test VID/PID; not unique, not for redistribution.
printf '%s\n' 0x1209 > "$g/idVendor"
printf '%s\n' 0x0001 > "$g/idProduct"
printf '%s\n' 0x0200 > "$g/bcdUSB"
if [ -e "$g/max_speed" ]; then
    printf '%s\n' high-speed > "$g/max_speed"
fi
mkdir "$g/strings/0x409"
printf '%s\n' PhoneKB > "$g/strings/0x409/manufacturer"
printf '%s\n' 'PhoneKB USB test' > "$g/strings/0x409/product"

mkdir "$k"
printf '%s\n' 1 > "$k/protocol"
printf '%s\n' 1 > "$k/subclass"
printf '%s\n' 8 > "$k/report_length"
printf '\005\001\011\006\241\001\005\007\031\340\051\347\025\000\045\001\165\001\225\010\201\002\225\001\165\010\201\003\225\005\165\001\005\010\031\001\051\005\221\002\225\001\165\003\221\003\225\006\165\010\025\000\045\145\005\007\031\000\051\145\201\000\300' > "$k/report_desc"

mkdir "$m"
printf '%s\n' 2 > "$m/protocol"
printf '%s\n' 1 > "$m/subclass"
printf '%s\n' 3 > "$m/report_length"
printf '\005\001\011\002\241\001\011\001\241\000\005\011\031\001\051\003\025\000\045\001\225\003\165\001\201\002\225\001\165\005\201\003\005\001\011\060\011\061\025\201\045\177\165\010\225\002\201\006\300\300' > "$m/report_desc"

verify() {
    fn=$1
    protocol=$2
    length=$3
    expected=$4
    [ "$(cat "$fn/protocol")" = "$protocol" ] || fail 'Protocol mismatch'
    [ "$(cat "$fn/subclass")" = 1 ] || fail 'Subclass mismatch'
    [ "$(cat "$fn/report_length")" = "$length" ] || fail 'Report length mismatch'
    hex=$(od -An -v -tx1 "$fn/report_desc" | tr -d '[:space:]')
    [ "$hex" = "$expected" ] || fail 'Descriptor mismatch'
    printf '%s: protocol=%s subclass=1 report_length=%s\n' "${fn##*/}" "$protocol" "$length"
    if [ -r "$fn/dev" ]; then
        printf 'dev: '; cat "$fn/dev"
    fi
    ls -ldZ "$fn" 2>/dev/null || ls -ld "$fn"
}
verify "$k" 1 8 '05010906a101050719e029e71500250175019508810295017508810395057501050819012905910295017503910395067508150025650507190029658100c0'
verify "$m" 2 3 '05010902a1010901a100050919012903150025019503750181029501750581030501093009311581257f750895028106c0c0'

mkdir "$c"
mkdir "$c/strings/0x409"
printf '%s\n' 'Keyboard and mouse' > "$c/strings/0x409/configuration"
printf '%s\n' 100 > "$c/MaxPower"
ln -s "$k" "$c/keyboard"
ln -s "$m" "$c/mouse"

baseline || fail 'Stock layout changed during setup'
owner=$(cat "$g/UDC") || fail 'Cannot read UDC'
[ -z "$owner" ] || fail 'Unexpected UDC binding'
printf '%s\n' 'Temporarily releasing the ADB gadget'
handoff=1
printf '\n' > "$stock/UDC" || fail 'Could not release ADB gadget'
printf '%s\n' "$udc" > "$g/UDC" || fail 'Could not bind test gadget (USB HAL may own UDC)'
[ "$(cat "$g/UDC")" = "$udc" ] || fail 'Test gadget bind not verified'
owner=$(cat "$stock/UDC") || fail 'Cannot read ADB binding'
[ -z "$owner" ] || fail 'Unexpected ADB binding'
printf '%s\n' 'Bound. Connect to your test PC now. No input will be sent.'
for node in /dev/hidg*; do
    [ -c "$node" ] || continue
    ls -ldZ "$node" 2>/dev/null || ls -ld "$node"
done

seen=0
last=
i=0
while [ "$i" -lt 90 ]; do
    [ "$(cat "$g/UDC")" = "$udc" ] || fail 'Test gadget lost UDC'
    stock_matches || fail 'Android USB configuration changed'
    owner=$(cat "$stock/UDC") || fail 'Cannot read ADB binding'
    [ -z "$owner" ] || fail 'ADB gadget rebound'
    current=$(cat "$state") || fail 'Cannot read UDC state'
    if [ "$current" != "$last" ]; then
        printf 'UDC state: %s\n' "$current"
        last=$current
    fi
    if [ "$current" = configured ]; then
        seen=1
    elif [ "$seen" = 1 ]; then
        break
    fi
    sleep 1
    i=$((i + 1))
done
if [ "$seen" = 1 ]; then
    printf '%s\n' 'Host configured: OK'
else
    fail 'Host configuration not observed'
fi
