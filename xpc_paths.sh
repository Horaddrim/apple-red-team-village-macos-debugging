#!/bin/bash

DIR="$(cd "$(dirname "$0")" && pwd)"
LLDB=0
[ "${1:-}" = "--lldb" ] && LLDB=1

for f in xpc_paths xpc_spy.dylib; do
    [ -e "$DIR/$f" ] || { echo "$f missing - run ./build.sh once" >&2; exit 1; }
done

MODES=(idle pipe connection connection-anon nsxpc-anon cfprefs)
WHAT=("Foundation loaded, nothing sent"
      "getpwnam(root) via libinfo"
      "xpc_connection -> cfprefsd"
      "xpc_connection, anonymous listener"
      "NSXPCConnection, anonymous listener"
      "CFPreferencesCopyAppValue")

ENCODING="$(printf '0x%X:0:0' "$(id -u)")"

run() {
    perl -e 'alarm 30; exec @ARGV' env __CF_USER_TEXT_ENCODING="$ENCODING" \
        DYLD_INSERT_LIBRARIES="$DIR/xpc_spy.dylib" "$DIR/xpc_paths" "$1" 2>&1 </dev/null
}

hits() { grep -c '^xpc >>' <<<"$1"; }
names() { sed -n 's/.*"rpc_name".*contents = "\([^"]*\)".*/\1/p' <<<"$1" | paste -sd, -; }

bp_hits() {
    local cmds out
    cmds=$(mktemp)
    printf '%s\n' 'settings set use-color false' \
        'breakpoint set -n xpc_pipe_routine -G true -C "bt 8"' \
        "process launch -- $1" > "$cmds"
    out=$(perl -e 'alarm 60; exec @ARGV' env __CF_USER_TEXT_ENCODING="$ENCODING" \
        script -q /dev/null lldb -b -s "$cmds" "$DIR/xpc_paths" 2>&1 | tr -d '\r')
    rm -f "$cmds"
    {
        echo "== $1"
        grep -E '^ *\*? *frame #[0-7]:' <<<"$out" | sed -E 's/ at \/.*$//; s/0x[0-9a-f]{9,16}/0x.../g'
        echo
    } >> "$FRAMES"
    grep -c 'frame #0:.*`xpc_pipe_routine' <<<"$out"
}

mkdir -p "$DIR/results"
FILE="$DIR/results/xpc-paths.txt"
FRAMES="$DIR/results/xpc-paths-lldb.txt"
[ "$LLDB" = 1 ] && : > "$FRAMES"

{
    printf 'date       %s\n' "$(date +%Y-%m-%dT%H:%M:%S%z)"
    printf 'macOS      %s (%s)\n' "$(sw_vers -productVersion)" "$(sw_vers -buildVersion)"
    printf 'kernel     %s\n' "$(uname -r)"
    printf 'hook       xpc_spy.dylib interposes xpc_pipe_routine\n'
    printf 'env        __CF_USER_TEXT_ENCODING pinned to this uid, so CoreFoundation skips its own getpwuid at load\n'
    [ "$LLDB" = 1 ] && printf 'lldb       breakpoint on xpc_pipe_routine, sees every call, interposable or not\n'
    echo
    printf '%-16s %-36s %-11s %-6s %-6s %s\n' mode path "round trip" hook lldb "what reached xpc_pipe_routine"
    for i in "${!MODES[@]}"; do
        out=$(run "${MODES[$i]}")
        rt=$(sed -n 's/^round trip: //p' <<<"$out")
        bp=-
        [ "$LLDB" = 1 ] && bp=$(bp_hits "${MODES[$i]}")
        seen=$(names "$out")
        printf '%-16s %-36s %-11s %-6s %-6s %s\n' "${MODES[$i]}" "${WHAT[$i]}" "${rt:-?}" "$(hits "$out")" "$bp" "${seen:--}"
    done
} | tee "$FILE"

printf '\nsaved to results/%s\n' "$(basename "$FILE")"
[ "$LLDB" = 1 ] && printf 'callers of each breakpoint hit: results/%s\n' "$(basename "$FRAMES")"
