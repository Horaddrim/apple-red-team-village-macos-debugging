#!/bin/bash

DIR="$(cd "$(dirname "$0")" && pwd)"
LLDB=0
[ "${1:-}" = "--lldb" ] && LLDB=1

for f in xpc_paths xpc_spy.dylib; do
    [ -e "$DIR/$f" ] || { echo "$f missing - run ./build.sh once" >&2; exit 1; }
done

MODES=(idle pipe connection connection-anon nsxpc-anon cfprefs)
WHAT=("Foundation loaded, nothing sent (baseline)"
      "getpwnam(root) via libinfo"
      "xpc_connection -> cfprefsd"
      "xpc_connection, anonymous listener"
      "NSXPCConnection, anonymous listener"
      "CFPreferencesCopyAppValue")

run() {
    perl -e 'alarm 30; exec @ARGV' env DYLD_INSERT_LIBRARIES="$DIR/xpc_spy.dylib" "$DIR/xpc_paths" "$1" 2>&1
}

hits() { grep -c '^xpc >>' <<<"$1"; }

bp_hits() {
    local cmds
    cmds=$(mktemp)
    local out
    cmds=$(mktemp)
    printf '%s\n' 'breakpoint set -n xpc_pipe_routine -G true -C "bt 6"' "process launch -- $1" > "$cmds"
    out=$(perl -e 'alarm 60; exec @ARGV' script -q /dev/null lldb -b -s "$cmds" "$DIR/xpc_paths" 2>&1 | tr -d '\r')
    rm -f "$cmds"
    {
        echo "== $1"
        grep -E '^ *\* *thread|^ *frame #[0-5]:' <<<"$out" | sed -E 's/ at \/.*$//; s/0x[0-9a-f]{9,16}/0x.../g'
        echo
    } >> "$FRAMES"
    grep -c 'frame #0:.*`xpc_pipe_routine' <<<"$out"
}
names() { sed -n 's/.*"rpc_name".*contents = "\([^"]*\)".*/\1/p' <<<"$1" | sort -u | paste -sd, -; }

BASE_OUT=$(run idle)
BASE=$(hits "$BASE_OUT")
BASE_NAMES=$(names "$BASE_OUT")

mkdir -p "$DIR/results"
FILE="$DIR/results/xpc-paths.txt"
FRAMES="$DIR/results/xpc-paths-lldb.txt"
[ "$LLDB" = 1 ] && : > "$FRAMES"

{
    printf 'date       %s\n' "$(date +%Y-%m-%dT%H:%M:%S%z)"
    printf 'macOS      %s (%s)\n' "$(sw_vers -productVersion)" "$(sw_vers -buildVersion)"
    printf 'kernel     %s\n' "$(uname -r)"
    printf 'hook       xpc_spy.dylib interposes xpc_pipe_routine\n'
    printf 'baseline   %s hit(s) at startup: %s\n' "$BASE" "${BASE_NAMES:--}"
    echo
    [ "$LLDB" = 1 ] && printf 'lldb       breakpoint on xpc_pipe_routine, counts calls from inside libxpc too\n\n'
    printf '%-16s %-42s %-11s %-9s %-14s %s\n' mode path "round trip" "new hits" "rpc_name seen" "lldb calls"
    for i in "${!MODES[@]}"; do
        out=$(run "${MODES[$i]}")
        rt=$(sed -n 's/^round trip: //p' <<<"$out")
        extra=$(( $(hits "$out") - BASE ))
        seen=$(comm -23 <(names "$out" | tr ',' '\n' | sort) <(tr ',' '\n' <<<"$BASE_NAMES" | sort) | paste -sd, -)
        bp=-
        [ "$LLDB" = 1 ] && bp=$(bp_hits "${MODES[$i]}")
        printf '%-16s %-42s %-11s %-9s %-14s %s\n' "${MODES[$i]}" "${WHAT[$i]}" "${rt:-?}" "$extra" "${seen:--}" "$bp"
    done
} | tee "$FILE"

printf '\nsaved to results/%s\n' "$(basename "$FILE")"
[ "$LLDB" = 1 ] && printf 'callers of each breakpoint hit: results/%s\n' "$(basename "$FRAMES")"
