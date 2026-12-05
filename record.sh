#!/bin/bash

DIR="$(cd "$(dirname "$0")" && pwd)"
OUT="$DIR/slides/debugging-macos-deep-dive/public/casts"
PASS=amindneedsbookslikeaswordneedsawhetstone

D=$'\033[2m'
N=$'\033[0m'
RED=$'\033[31m'
GREEN=$'\033[32m'
AMBER=$'\033[33m'
BLUE=$'\033[34m'

say() {
    local text="$1"
    local i
    printf '%s$%s ' "$D" "$N"
    sleep 0.6
    for ((i = 0; i < ${#text}; i++)); do
        printf '%s' "${text:i:1}"
        sleep 0.035
    done
    sleep 0.5
    printf '\n'
}

slow() {
    local text="$1"
    local i
    for ((i = 0; i < ${#text}; i++)); do
        printf '%s' "${text:i:1}"
        sleep 0.06
    done
    printf '\n'
}

clear_screen() {
    printf '\033[H\033[2J'
}

paint_reveal() {
    sed -l -E \
        -e "s/\(os\/kern\) failure \(0x5\)/${BLUE}&${N}/" \
        -e "/^--- xor/{n;s/.*/${GREEN}&${N}/;}"
}

paint_lldb() {
    sed -l -E \
        -e "s/P_TRACED=1/${AMBER}&${N}/" \
        -e "s/(CS_DEBUGGED|CS_INVALID_ALLOWED)/${AMBER}&${N}/" \
        -e "s/stop reason = breakpoint [0-9.]+/${AMBER}&${N}/" \
        -e "s/debugger detected/${RED}&${N}/"
}

paint_hddb() {
    sed -l -E \
        -e "s/\*\*\* trapped \*\*\*/${GREEN}&${N}/" \
        -e "s/P_TRACED=0/${GREEN}&${N}/" \
        -e "s/brk #0/${GREEN}&${N}/"
}

paint_xpc() {
    sed -l -E \
        -e "s/xpc >>/${AMBER}&${N}/" \
        -e "s/xpc <</${GREEN}&${N}/" \
        -e "s/\"(getpwnam|rpc_name)\"/${GREEN}&${N}/"
}

clip_xpc_spy() {
    say "dyld_info -exports /usr/lib/system/libxpc.dylib | grep _xpc_pipe_routine"
    dyld_info -exports /usr/lib/system/libxpc.dylib 2>/dev/null | grep '_xpc_pipe_routine$'
    sleep 2.5
    clear_screen
    say "DYLD_INSERT_LIBRARIES=./xpc_spy.dylib ./xpc_probe root"
    DYLD_INSERT_LIBRARIES=./xpc_spy.dylib ./xpc_probe root 2>&1 | paint_xpc
    sleep 5
}

clip_d1_interpose() {
    say "./target wrong"
    ./target wrong
    sleep 3
    clear_screen
    say "DYLD_INSERT_LIBRARIES=./interpose.dylib ./target wrong"
    DYLD_INSERT_LIBRARIES=./interpose.dylib ./target wrong
    sleep 4
}

clip_d4_reveal() {
    say "./reveal_password.sh"
    { sleep 2.5; printf x; } | ./reveal_password.sh 2>&1 | paint_reveal
    sleep 4
    clear_screen
    say './reveal_password.sh "" target-hardened'
    { sleep 2.5; printf x; } | ./reveal_password.sh "" target-hardened 2>&1 | paint_reveal
    sleep 4
}

clip_d3_lldb_detect() {
    say "./lldb_demo.sh"
    { sleep 6; slow continue; sleep 4; slow quit; sleep 1; } |
        script -q /dev/null ./lldb_demo.sh 2>&1 | paint_lldb
    sleep 3
}

clip_d9_hddb_break() {
    say "./breakpoint_demo.sh"
    { sleep 3; printf x; } | ./breakpoint_demo.sh 2>&1 | paint_hddb
    sleep 4
}

CLIPS=(d1_interpose d4_reveal d3_lldb_detect d9_hddb_break xpc_spy)

STARTED=()
fresh_targets() {
    ./target "$PASS" hold </dev/null >/dev/null 2>&1 &
    STARTED+=($!)
    ./target-hardened "$PASS" hold </dev/null >/dev/null 2>&1 &
    STARTED+=($!)
    sleep 1
}
stop_targets() {
    if [ ${#STARTED[@]} -gt 0 ]; then
        kill "${STARTED[@]}" 2>/dev/null
        wait "${STARTED[@]}" 2>/dev/null
    fi
    STARTED=()
}
trap stop_targets EXIT

cd "$DIR" || exit 1

if [ "$1" = "--play" ]; then
    "clip_$2"
    exit
fi

for f in target target-hardened interpose.dylib hddb csflags xpc_spy.dylib xpc_probe; do
    [ -e "$DIR/$f" ] || { echo "$f missing - run ./build.sh once" >&2; exit 1; }
done
command -v asciinema >/dev/null || { echo "asciinema missing - brew install asciinema" >&2; exit 1; }

WANT=("$@")
[ ${#WANT[@]} -gt 0 ] || WANT=("${CLIPS[@]}")

mkdir -p "$OUT"
for c in "${WANT[@]}"; do
    declare -F "clip_$c" >/dev/null || { echo "no clip: $c (have: ${CLIPS[*]})" >&2; exit 1; }
    name="${c//_/-}"
    case "$c" in
        d1_interpose)   size=76x16 ;;
        d4_reveal)      size=80x18 ;;
        d3_lldb_detect) size=84x24 ;;
        d9_hddb_break)  size=84x26 ;;
        xpc_spy)        size=112x24 ;;
        *)              size=100x30 ;;
    esac
    case "$c" in
        d4_reveal|d9_hddb_break) fresh_targets ;;
    esac
    asciinema rec --headless --quiet --overwrite \
        --output-format asciicast-v2 --window-size "$size" \
        --command "./record.sh --play $c" \
        "$OUT/$name.cast" || exit 1
    stop_targets
    sed -i '' -e "s#$DIR/#./#g" -e "s#$DIR#.#g" -e "s#$HOME#~#g" "$OUT/$name.cast"
    if grep -q "$USER" "$OUT/$name.cast"; then
        echo "warning: casts/$name.cast still mentions $USER" >&2
    fi
    echo "recorded casts/$name.cast"
done
