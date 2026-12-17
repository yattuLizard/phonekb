#!/system/bin/sh
set -eu

fail() { printf '%s\n' "$*" >&2; exit 1; }

[ "$#" -eq 1 ] || fail 'Usage: sh test-hid-bind.sh --test-bind | --test-bind-midi'
case "$1" in
    --test-bind|--test-bind-midi) mode=$1 ;;
    *) fail 'Unknown test mode' ;;
esac
[ "$(id -u)" = 0 ] || fail 'Root required'
[ "$(getenforce)" = Enforcing ] || fail 'SELinux must be Enforcing'
[ "$(getprop ro.product.model)" = CPH2653 ] || fail 'Unsupported test device'
base=/config/usb_gadget
g=$base/phonekb-bind-test
udc=a600000.dwc3
state=/sys/class/udc/$udc/state
k=$g/functions/hid.keyboard
m=$g/functions/hid.mouse
c=$g/configs/c.1
attempted=0
restore_midi=0

idle() {
    [ "$(getprop sys.usb.config)" = none ] &&
    [ "$(getprop sys.usb.state)" = none ] &&
    [ "$(getprop sys.usb.configfs)" = 1 ] &&
    [ "$(getprop sys.usb.ffs.ready)" = 0 ] &&
    [ "$(getprop init.svc.adbd)" = stopped ] || return 1
    for path in "$base/g1" "$base/g2"; do
        [ -d "$path" ] || return 1
        owner=$(cat "$path/UDC") || return 1
        [ -z "$owner" ] || return 1
    done
    for path in "$base"/*; do
        [ -d "$path" ] || continue
        case "$path" in "$base/g1"|"$base/g2"|"$g") ;; *) return 1 ;; esac
    done
}

status() {
    for prop in sys.usb.config sys.usb.state sys.usb.configfs sys.usb.ffs.ready init.svc.adbd; do
        printf '%s: %s\n' "$prop" "$(getprop "$prop")"
    done
    for path in "$base/g1" "$base/g2" "$g"; do
        [ -d "$path" ] || continue
        printf '%s UDC: ' "$path"
        cat "$path/UDC" || return 1
    done
}

midi_active() {
    [ "$(getprop sys.usb.config)" = midi ] &&
    [ "$(getprop sys.usb.state)" = midi ] &&
    [ "$(getprop sys.usb.configfs)" = 1 ] &&
    [ "$(getprop sys.usb.ffs.ready)" = 0 ] &&
    [ "$(getprop init.svc.adbd)" = stopped ] &&
    [ "$(cat "$base/g1/UDC")" = "$udc" ] &&
    owner=$(cat "$base/g2/UDC") && [ -z "$owner" ]
}

resume_midi() {
    if [ -e "$g" ]; then
        owner=$(cat "$g/UDC") && [ -z "$owner" ] || return 1
    fi
    [ "$(settings get global adb_enabled)" = 0 ] || return 1
    [ "$(getprop sys.usb.configfs)" = 1 ] || return 1
    case "$(getprop sys.usb.config)" in
        none)
            for path in "$base/g1" "$base/g2"; do
                owner=$(cat "$path/UDC") && [ -z "$owner" ] || return 1
            done
            setprop sys.usb.config midi || return 1
            ;;
        midi) ;;
        *) return 1 ;;
    esac
    j=0
    while [ "$j" -lt 10 ]; do
        if midi_active; then
            printf '%s\n' 'MIDI restore: OK'
            return 0
        fi
        [ "$(getprop sys.usb.config)" = midi ] || return 1
        sleep 1
        j=$((j + 1))
    done
    return 1
}

cleanup() {
    rc=$?
    trap - 0 HUP INT TERM
    set +e
    if [ "$attempted" = 1 ]; then
        if ! owner=$(cat "$g/UDC"); then
            printf '%s\n' 'ERROR: cannot read test binding; unplug USB and reboot' >&2
            exit 1
        fi
        if [ "$owner" = "$udc" ]; then
            printf '\n' > "$g/UDC" || {
                printf '%s\n' 'ERROR: unbind failed; unplug USB and reboot' >&2
                exit 1
            }
        elif [ -n "$owner" ]; then
            printf '%s\n' 'ERROR: unexpected controller; unplug USB and reboot' >&2
            exit 1
        fi
        if ! owner=$(cat "$g/UDC") || [ -n "$owner" ]; then
            printf '%s\n' 'ERROR: unbind not verified; unplug USB and reboot' >&2
            exit 1
        fi
        printf '%s\n' 'Test gadget unbound: OK'
    fi
    if [ -d "$g" ]; then
        printf '%s\n' 'Test gadget retained until reboot'
    fi
    if [ "$restore_midi" = 1 ]; then
        if ! resume_midi; then
            printf '%s\n' 'ERROR: MIDI restore not verified; unplug USB and reboot' >&2
            rc=1
        fi
    fi
    exit "$rc"
}

status
[ "$(settings get global adb_enabled)" = 0 ] || fail 'Turn off USB debugging in Settings'
[ "$(cat "$state")" = 'not attached' ] || fail 'Disconnect USB cable first'
if [ -e "$g" ]; then
    owner=$(cat "$g/UDC") || fail 'Cannot read test binding'
    [ -z "$owner" ] || fail 'Test gadget already bound; reboot'
fi
for path in "$base"/*; do
    [ -d "$path" ] || continue
    case "$path" in "$base/g1"|"$base/g2"|"$g") ;; *) fail 'Unexpected gadget layout' ;; esac
done

[ -d /sys/class/android_usb/android0 ] &&
[ -d /sys/class/android_usb/android1 ] || fail 'USB device registry inconsistent; reboot'
for path in /sys/class/android_usb/android[0-9]*; do
    case "$path" in
        /sys/class/android_usb/android0|/sys/class/android_usb/android1) ;;
        /sys/class/android_usb/android2) [ -d "$g" ] || fail 'Stale Android USB device; reboot' ;;
        *) fail 'Unexpected Android USB device; reboot' ;;
    esac
done

trap cleanup 0
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM
if [ "$mode" = --test-bind-midi ]; then
    midi_active || fail 'Expected MIDI-only USB mode'
    restore_midi=1
    setprop sys.usb.config none || fail 'Could not suspend MIDI'
    j=0
    while ! idle; do
        [ "$j" -lt 10 ] || { status; fail 'Android USB did not become idle'; }
        sleep 1
        j=$((j + 1))
    done
    printf '%s\n' 'MIDI suspended: OK'
else
    idle || fail 'Android USB is not idle'
fi
if [ ! -e "$g" ]; then
    mkdir "$g" || fail 'Gadget creation failed; reboot'
    owner=$(cat "$g/UDC") || fail 'Cannot read UDC'
    [ -z "$owner" ] || fail 'Unexpected UDC binding'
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
    mkdir "$c"
    mkdir "$c/strings/0x409"
    printf '%s\n' 'Keyboard and mouse' > "$c/strings/0x409/configuration"
    printf '%s\n' 100 > "$c/MaxPower"
    ln -s "$k" "$c/keyboard"
    ln -s "$m" "$c/mouse"

else
    printf '%s\n' 'Reusing test gadget'
fi

[ -d /sys/class/android_usb/android2 ] || fail 'USB device registration not verified; reboot'
owner=$(cat "$g/UDC") || fail 'Cannot read UDC'
[ -z "$owner" ] || fail 'Test gadget already bound; reboot'
vid=$(cat "$g/idVendor") || fail 'Cannot read idVendor'
pid=$(cat "$g/idProduct") || fail 'Cannot read idProduct'
bcd=$(cat "$g/bcdUSB") || fail 'Cannot read bcdUSB'
product=$(cat "$g/strings/0x409/product") || fail 'Cannot read product'
printf 'idVendor: %s\nidProduct: %s\nbcdUSB: %s\nproduct: %s\n' "$vid" "$pid" "$bcd" "$product"
[ "$vid" = 0x1209 ] && [ "$pid" = 0x0001 ] &&
[ "$product" = 'PhoneKB USB test' ] || fail 'Unexpected test gadget identity; reboot'
# composite_setup() can update bcdUSB after a descriptor request.
case "$bcd" in
    0x0200|0x0201|0x0210) ;;
    *) fail 'Unexpected USB version; reboot' ;;
esac
if [ -e "$g/max_speed" ]; then
    [ "$(cat "$g/max_speed")" = high-speed ] || fail 'Unexpected speed setting; reboot'
fi
for fnpath in "$g/functions/"*; do
    case "$fnpath" in "$k"|"$m") ;; *) fail 'Unexpected HID functions; reboot' ;; esac
done
for cfgpath in "$g/configs/"*; do
    [ "$cfgpath" = "$c" ] || fail 'Unexpected configuration; reboot'
done
for link in "$c/"*; do
    [ -L "$link" ] || continue
    case "$link" in "$c/keyboard"|"$c/mouse") ;; *) fail 'Unexpected configuration link; reboot' ;; esac
done
[ -L "$c/keyboard" ] && [ -L "$c/mouse" ] || fail 'Missing HID links; reboot'
key_link=$(readlink -f "$c/keyboard") &&
key_target=$(readlink -f "$k") &&
mouse_link=$(readlink -f "$c/mouse") &&
mouse_target=$(readlink -f "$m") &&
[ -n "$key_target" ] && [ -n "$mouse_target" ] &&
[ "$key_link" = "$key_target" ] && [ "$mouse_link" = "$mouse_target" ] ||
    fail 'Wrong HID links; reboot'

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


idle || fail 'Android USB changed during setup'
[ "$(cat "$state")" = 'not attached' ] || fail 'Disconnect USB cable first'
for attr in bMaxPacketSize0 bDeviceClass bDeviceSubClass bDeviceProtocol bcdUSB max_speed; do
    [ -r "$g/$attr" ] || continue
    printf '%s: ' "$attr"
    cat "$g/$attr"
done
attempted=1
printf '%s\n' "$udc" > "$g/UDC" || fail 'Could not bind test gadget'
[ "$(cat "$g/UDC")" = "$udc" ] || fail 'Test gadget bind not verified'
idle || fail 'Android USB became active'
printf '%s\n' 'Bound. Connect to your test PC now. No input will be sent.'
for node in /dev/hidg*; do
    [ -c "$node" ] || continue
    ls -ldZ "$node" 2>/dev/null || ls -ld "$node"
done

seen=0
last=
i=0
while [ "$i" -lt 480 ]; do
    [ "$(cat "$g/UDC")" = "$udc" ] || fail 'Test gadget lost UDC'
    if [ $((i % 4)) -eq 0 ]; then
        idle || fail 'Android USB became active'
    fi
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
    sleep 0.25
    i=$((i + 1))
done
[ "$seen" = 1 ] || fail 'Host configuration not observed'
printf '%s\n' 'Host configured: OK'
