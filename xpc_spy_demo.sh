#!/bin/sh

DIR="$(cd "$(dirname "$0")" && pwd)"
USER_ARG="${1:-root}"

for f in xpc_spy.dylib xpc_probe; do
    [ -e "$DIR/$f" ] || { echo "$f missing - run ./build.sh once" >&2; exit 1; }
done

echo "--- sem o spy ---"
"$DIR/xpc_probe" "$USER_ARG"

echo "--- com o spy ---"
DYLD_INSERT_LIBRARIES="$DIR/xpc_spy.dylib" "$DIR/xpc_probe" "$USER_ARG"

echo "--- com o spy, via xpc_connection: o hook fica quieto ---"
DYLD_INSERT_LIBRARIES="$DIR/xpc_spy.dylib" "$DIR/xpc_probe" --connection
