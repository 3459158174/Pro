#!/usr/bin/env bash
# Builds the same core the iPad app uses (crates/core) as a static library, with its Swift
# bindings, into ios12-lite/Generated — for a deployment target of iOS 12, which the app it is cut
# from does not allow.
#
#   lib/<platform>/libprocraft_core.a     the core for the device (iphoneos) or the simulator
#   ProCraftCore.swift                    the bindings, compiled into the app
#   include/ProCraftCoreFFI.h             their C half, a module on the Swift import path
#   include/module.modulemap
#
# Usage: ios12-lite/build-rust.sh [iphoneos | iphonesimulator]
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="$ROOT/ios12-lite/Generated"
PLATFORM="${1:-${PLATFORM_NAME:-iphoneos}}"
case "$PLATFORM" in
  iphoneos) TARGET=aarch64-apple-ios ;;
  iphonesimulator) TARGET=aarch64-apple-ios-sim ;;
  *) echo "unknown platform: $PLATFORM" >&2; exit 2 ;;
esac
export PATH="$HOME/.cargo/bin:$PATH"
unset SDKROOT
if [ -n "${DEVELOPER_SDK_DIR:-}" ]; then
  export LIBRARY_PATH="$DEVELOPER_SDK_DIR/MacOSX.sdk/usr/lib${LIBRARY_PATH:+:$LIBRARY_PATH}"
fi
# the one line that differs from ios/build-rust.sh
export IPHONEOS_DEPLOYMENT_TARGET=12.0
TARGET_DIR="${CARGO_TARGET_DIR:-$ROOT/target}"

cd "$ROOT"
echo "==> the core for $PLATFORM ($TARGET), iOS 12"
cargo rustc --locked --release --target "$TARGET" -p procraft-core --lib --crate-type staticlib
mkdir -p "$OUT/lib/$PLATFORM" "$OUT/include"
cp "$TARGET_DIR/$TARGET/release/libprocraft_core.a" "$OUT/lib/$PLATFORM/libprocraft_core.a"

echo "==> its Swift bindings"
BINDINGS="$OUT/bindings"
rm -rf "$BINDINGS"
cargo run --quiet --locked -p procraft-bindgen -- generate "$OUT/lib/$PLATFORM/libprocraft_core.a" \
  --language swift --out-dir "$BINDINGS" --no-format
update() { cmp -s "$1" "$2" || cp "$1" "$2"; }
update "$BINDINGS/ProCraftCore.swift" "$OUT/ProCraftCore.swift"
update "$BINDINGS/ProCraftCoreFFI.h" "$OUT/include/ProCraftCoreFFI.h"
update "$BINDINGS/ProCraftCoreFFI.modulemap" "$OUT/include/module.modulemap"
rm -rf "$BINDINGS"

echo "==> done: $OUT"
