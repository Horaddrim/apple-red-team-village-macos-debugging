#!/bin/sh

DIR="$(cd "$(dirname "$0")" && pwd)"

clang -O0 -g -Wl,-interposable -o "$DIR/target" "$DIR/src/target.c" || exit 1
codesign -s - -f --entitlements "$DIR/src/get-task-allow.plist" "$DIR/target" || exit 1

cp "$DIR/target" "$DIR/target-hardened" || exit 1
codesign -s - -f -o runtime "$DIR/target-hardened" || exit 1

clang -O0 -dynamiclib -Wl,-undefined,dynamic_lookup \
    -o "$DIR/interpose.dylib" "$DIR/src/interpose.c" || exit 1

clang -O0 -dynamiclib -Wl,-undefined,dynamic_lookup \
    -o "$DIR/xpc_spy.dylib" "$DIR/src/xpc_spy.c" || exit 1

clang -O0 -g -Wall -Wextra \
    -o "$DIR/xpc_probe" "$DIR/src/xpc_probe.c" || exit 1

clang -O0 -g -Wall -Wextra -fobjc-arc -framework Foundation \
    -o "$DIR/xpc_paths" "$DIR/src/xpc_paths.m" || exit 1

# hddb needs the server half of mach_exc.defs. mig(1) generates it; the .defs
# ships in the SDK, so there is nothing vendored in this tree.
SDK="$(xcrun --show-sdk-path)"
mkdir -p "$DIR/gen" || exit 1
mig -user "$DIR/gen/mach_excUser.c" \
    -server "$DIR/gen/mach_excServer.c" \
    -header "$DIR/gen/mach_exc.h" \
    -I"$SDK/usr/include" \
    "$SDK/usr/include/mach/mach_exc.defs" >/dev/null || exit 1

clang -O0 -g -Wall -Wextra \
    -o "$DIR/hddb" "$DIR/src/hddb.c" \
    "$DIR/gen/mach_excServer.c" "$DIR/gen/mach_excUser.c" || exit 1

clang -O0 -g -Wall -Wextra \
    -o "$DIR/csflags" "$DIR/src/csflags.c" || exit 1

clang -O0 -g -Wall -Wextra \
    -o "$DIR/tfp" "$DIR/src/tfp.c" || exit 1
