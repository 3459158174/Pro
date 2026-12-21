#!/usr/bin/env bash
# Makes ProCraft Lite's unsigned .ipa into $DIST (default dist/), on a Mac or a macOS CI runner:
#
#   ProCraftLite-unsigned.ipa    signed by whoever installs it (with their own Apple ID:
#                                Sideloadly, AltStore, SideStore, ...)
#
# Usage: ios12-lite/build-ipa.sh
#
# Needs Xcode 16 or older (Xcode 26 refuses deployment targets below iOS 15), XcodeGen
# (brew install xcodegen) and Rust with the aarch64-apple-ios target. No Apple account: nothing is
# signed.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST="$(mkdir -p "${DIST:-$ROOT/dist}" && cd "${DIST:-$ROOT/dist}" && pwd)"
TARGET_DIR="${CARGO_TARGET_DIR:-$ROOT/target}"
WORK="$TARGET_DIR/ios12-package"
IPA="$DIST/ProCraftLite-unsigned.ipa"
echo "==> ProCraft Lite for iOS 12, unsigned"

bash "$ROOT/ios12-lite/build-rust.sh" iphoneos
(cd "$ROOT/ios12-lite" && xcodegen generate --spec project.yml)

rm -rf "$WORK"
xcodebuild -project "$ROOT/ios12-lite/ProCraftLite.xcodeproj" -scheme ProCraftLite \
  -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' \
  -archivePath "$WORK/ProCraftLite.xcarchive" archive \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=""

APP="$WORK/ProCraftLite.xcarchive/Products/Applications/ProCraftLite.app"
[ -d "$APP" ] || { echo "error: the archive has no ProCraftLite.app" >&2; exit 1; }
mkdir -p "$WORK/ipa/Payload"
ditto "$APP" "$WORK/ipa/Payload/ProCraftLite.app"
# iOS 12.5's built-in Swift runtime is Swift 5.0; the binary is built by Xcode 16 (Swift 6) and
# needs the newer runtime, so Frameworks/libswift*.dylib must stay inside the app.
PAYLOAD_APP="$WORK/ipa/Payload/ProCraftLite.app"
[ -d "$PAYLOAD_APP/Frameworks" ] || { echo "error: no embedded Swift runtime in $PAYLOAD_APP" >&2; exit 1; }
# Re-signing tools replace an existing signature in place; hand every Mach-O an ad-hoc one so old
# zsign builds do not have to realloc the Mach-O header ("Can't find CodeSignature segment").
codesign --force --deep --sign - "$PAYLOAD_APP"
rm -f "$IPA"
(cd "$WORK/ipa" && zip -qry "$IPA" Payload)
echo "wrote $IPA"
ls -l "$DIST"
