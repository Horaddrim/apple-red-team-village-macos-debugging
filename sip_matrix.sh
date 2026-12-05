#!/bin/bash

DIR="$(cd "$(dirname "$0")" && pwd)"
PASS=amindneedsbookslikeaswordneedsawhetstone
NAP=3017

for f in tfp target target-hardened interpose.dylib; do
    [ -x "$DIR/$f" ] || { echo "$f missing - run ./build.sh once" >&2; exit 1; }
done

case "$(csrutil status 2>/dev/null | sed -n 's/.*status: //p')" in
    enabled.)  SIP=on ;;
    disabled.) SIP=off ;;
    *)         SIP=custom ;;
esac

if [ "$(id -u)" -eq 0 ]; then
    [ -n "$SUDO_USER" ] || { echo "run it as: sudo ./sip_matrix.sh  (the targets must stay yours)" >&2; exit 1; }
    WHO=root
    AS=(sudo -u "$SUDO_USER")
else
    WHO=user
    AS=()
fi

PIDS=()
cleanup() { [ ${#PIDS[@]} -gt 0 ] && kill "${PIDS[@]}" 2>/dev/null; }
trap cleanup EXIT

start() {
    local match="$1"
    shift
    "${AS[@]}" "$@" >/dev/null 2>&1 &
    sleep 1
    local p
    p=$(pgrep -n -f "$match")
    [ -n "$p" ] || { echo "could not start: $*" >&2; exit 1; }
    PIDS+=("$p")
}

start "^$DIR/target $PASS hold\$" "$DIR/target" "$PASS" hold
start "^$DIR/target-hardened $PASS hold\$" "$DIR/target-hardened" "$PASS" hold
start "^/bin/sleep $NAP\$" /bin/sleep "$NAP"

mkdir -p "$DIR/results"
FILE="$DIR/results/sip-$SIP-$WHO.txt"

HEAD=$(
    printf 'date       %s\n' "$(date +%Y-%m-%dT%H:%M:%S%z)"
    printf 'macOS      %s (%s)\n' "$(sw_vers -productVersion)" "$(sw_vers -buildVersion)"
    printf 'kernel     %s\n' "$(uname -r)"
    printf 'csrutil    %s\n' "$(csrutil status 2>/dev/null | sed -n 's/.*status: //p')"
    csrutil status 2>/dev/null | sed '1d; /^[[:space:]]*$/d; s/^[[:space:]]*/           /'
    printf 'boot-args  %s\n' "$(nvram boot-args 2>/dev/null | cut -f2- || true)"
    printf 'run        SIP %s, caller %s, targets owned by the invoking user\n' "$SIP" "$WHO"
    printf '           dyld test runs as the caller; lldb attaches as the caller\n'
)

OUT=$(TFP_COLOR=1 "$DIR/tfp" "${PIDS[@]}" 1)

paint() {
    case "$1" in
        fired|attached)  printf '\033[32m%-16s\033[0m' "$1" ;;
        blocked|refused) printf '\033[34m%-16s\033[0m' "$1" ;;
        *)               printf '%-16s' "$1" ;;
    esac
}

dyld_row() {
    case "$(DYLD_INSERT_LIBRARIES="$DIR/interpose.dylib" "$DIR/$1" wrong 2>&1)" in
        *hello*)           echo fired ;;
        *"access denied"*) echo blocked ;;
        *)                 echo "?" ;;
    esac
}

lldb_row() {
    case "$(perl -e 'alarm 60; exec @ARGV' lldb -b -p "$1" -o "process detach" 2>&1)" in
        *"attach failed"*) echo refused ;;
        *detached*)        echo attached ;;
        *)                 echo "?" ;;
    esac
}

BEH=$(
    printf '%-24s %-16s %s\n' "behaviour" "target" "target-hardened"
    printf '%-24s %s%s\n' "DYLD_INSERT hook" "$(paint "$(dyld_row target)")" "$(paint "$(dyld_row target-hardened)")"
    printf '%-24s %s%s\n' "lldb attach" "$(paint "$(lldb_row "${PIDS[0]}")")" "$(paint "$(lldb_row "${PIDS[1]}")")"
)

printf '%s\n\n%s\n\n%s\n' "$HEAD" "$OUT" "$BEH"
printf '%s\n\n%s\n\n%s\n' "$HEAD" "$OUT" "$BEH" | sed $'s/\x1b\\[[0-9;]*m//g' > "$FILE"
[ "$WHO" = root ] && chown "$SUDO_USER" "$FILE" "$DIR/results"

printf '\nsaved to results/%s\n' "$(basename "$FILE")"
