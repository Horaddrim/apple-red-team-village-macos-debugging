#!/bin/bash

DIR="$(cd "$(dirname "$0")" && pwd)"
OUT="$DIR/slides/debugging-macos-deep-dive/public/casts"

D=$'\033[2m'
N=$'\033[0m'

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

clip_d1_interpose() {
    cd "$DIR" || exit 1
    say "./target wrong"
    ./target wrong
    sleep 3
    printf '\033[H\033[2J'
    say "DYLD_INSERT_LIBRARIES=./interpose.dylib ./target wrong"
    DYLD_INSERT_LIBRARIES=./interpose.dylib ./target wrong
    sleep 4
}

CLIPS=(d1_interpose)

if [ "$1" = "--play" ]; then
    "clip_$2"
    exit
fi

for f in target interpose.dylib; do
    [ -e "$DIR/$f" ] || { echo "$f missing - run ./build.sh once" >&2; exit 1; }
done
command -v asciinema >/dev/null || { echo "asciinema missing - brew install asciinema" >&2; exit 1; }

WANT=("$@")
[ ${#WANT[@]} -gt 0 ] || WANT=("${CLIPS[@]}")

mkdir -p "$OUT"
cd "$DIR" || exit 1
for c in "${WANT[@]}"; do
    declare -F "clip_$c" >/dev/null || { echo "no clip: $c (have: ${CLIPS[*]})" >&2; exit 1; }
    name="${c/_/-}"
    case "$c" in
        d1_interpose) size=76x16 ;;
        *)            size=100x30 ;;
    esac
    asciinema rec --headless --quiet --overwrite \
        --output-format asciicast-v2 --window-size "$size" \
        --command "./record.sh --play $c" \
        "$OUT/$name.cast" || exit 1
    echo "recorded casts/$name.cast"
done
