#!/system/bin/sh
set -eu

fail() { printf '%s\n' "$*" >&2; exit 1; }
[ "$(id -u)" = 0 ] || fail 'Root required'
[ "$(getenforce)" = Enforcing ] || fail 'SELinux must be Enforcing'
[ "$#" -eq 1 ] && [ "$1" = --test-unbound ] || fail 'Usage: sh test-hid-unbound.sh --test-unbound'
[ -d /config/usb_gadget ] || fail 'ConfigFS not available'
for udc in /sys/class/udc/*; do
    [ -d "$udc" ] || continue
    [ "$(cat "$udc/state")" = 'not attached' ] || fail 'Disconnect USB cable first'
done

g=/config/usb_gadget/phonekb-test-$$
k="$g/functions/hid.keyboard"
m="$g/functions/hid.mouse"
c="$g/configs/c.1"

cleanup() {
    rc=$?
    trap - 0 HUP INT TERM
    set +e
    if [ -d "$g" ]; then
        if ! bound=$(cat "$g/UDC" 2>/dev/null) || [ -n "$bound" ]; then
            printf 'ERROR: unexpected UDC state; left %s untouched\n' "$g" >&2
            exit 1
        fi
        [ ! -L "$c/keyboard" ] || rm "$c/keyboard" || rc=1
        [ ! -L "$c/mouse" ] || rm "$c/mouse" || rc=1
        [ ! -d "$c" ] || rmdir "$c" || rc=1
        [ ! -d "$m" ] || rmdir "$m" || rc=1
        [ ! -d "$k" ] || rmdir "$k" || rc=1
        rmdir "$g" || rc=1
    fi
    if [ -e "$g" ]; then
        printf 'ERROR: cleanup incomplete: %s\n' "$g" >&2
        rc=1
    else
        printf '%s\n' 'Cleanup: OK'
    fi
    exit "$rc"
}

printf '%s\n' '=== PhoneKB unbound HID test ==='
printf 'SELinux: '; getenforce
printf 'Gadget: %s\n' "$g"
mkdir "$g"
trap cleanup 0
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM
bound=$(cat "$g/UDC") || fail 'Cannot read UDC state'
[ -z "$bound" ] || fail 'Unexpected UDC binding'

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
ln -s "$k" "$c/keyboard"
ln -s "$m" "$c/mouse"
[ -L "$c/keyboard" ] && [ -L "$c/mouse" ] || fail 'Link failed'
bound=$(cat "$g/UDC") || fail 'Cannot read UDC state'
[ -z "$bound" ] || fail 'Unexpected UDC binding'
printf '%s\n' 'HID functions and config links: OK (unbound)'
