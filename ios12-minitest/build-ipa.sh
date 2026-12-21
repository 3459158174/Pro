#!/usr/bin/env bash
# Builds a tiny Objective-C UIKit app for iOS 12 as an unsigned .ipa (dist/minitest-unsigned.ipa).
# Used to tell apart "signing / profile / OTA side is broken" from "ProCraft Lite itself is broken".
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST="$(mkdir -p "${DIST:-$ROOT/dist}" && cd "${DIST:-$ROOT/dist}" && pwd)"
WORK="$ROOT/target/ios12-minitest"
IPA="$DIST/minitest-unsigned.ipa"
APP="$WORK/ipa/Payload/ProCraftLite.app"

rm -rf "$WORK"
mkdir -p "$APP"

SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
echo "==> clang $SDK"
xcrun --sdk iphoneos clang -arch arm64 -miphoneos-version-min=12.0 -fobjc-arc -O2 \
  -isysroot "$SDK" -framework UIKit -framework Foundation \
  "$ROOT/ios12-minitest/main.m" -o "$APP/ProCraftLite"

cp "$ROOT"/ios12-lite/ProCraftLite/Icon-*.png "$APP/"

cat > "$APP/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key>
	<string>en</string>
	<key>CFBundleDisplayName</key>
	<string>Minitest</string>
	<key>CFBundleExecutable</key>
	<string>ProCraftLite</string>
	<key>CFBundleIdentifier</key>
	<string>io.github.artcraftandroid.procraftlite</string>
	<key>CFBundleInfoDictionaryVersion</key>
	<string>6.0</string>
	<key>CFBundleName</key>
	<string>Minitest</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleShortVersionString</key>
	<string>0.2.0</string>
	<key>CFBundleSupportedPlatforms</key>
	<array>
		<string>iPhoneOS</string>
	</array>
	<key>CFBundleVersion</key>
	<string>6</string>
	<key>CFBundleIcons~ipad</key>
	<dict>
		<key>CFBundlePrimaryIcon</key>
		<dict>
			<key>CFBundleIconFiles</key>
			<array>
				<string>Icon-76</string>
				<string>Icon-76@2x</string>
				<string>Icon-40</string>
				<string>Icon-40@2x</string>
				<string>Icon-29</string>
				<string>Icon-29@2x</string>
				<string>Icon-20</string>
				<string>Icon-20@2x</string>
				<string>Icon-83.5@2x</string>
			</array>
		</dict>
	</dict>
	<key>LSRequiresIPhoneOS</key>
	<true/>
	<key>MinimumOSVersion</key>
	<string>12.0</string>
	<key>UIDeviceFamily</key>
	<array>
		<integer>2</integer>
	</array>
	<key>UIRequiredDeviceCapabilities</key>
	<array>
		<string>arm64</string>
	</array>
	<key>UIRequiresFullScreen</key>
	<true/>
	<key>UISupportedInterfaceOrientations~ipad</key>
	<array>
		<string>UIInterfaceOrientationPortrait</string>
		<string>UIInterfaceOrientationPortraitUpsideDown</string>
		<string>UIInterfaceOrientationLandscapeLeft</string>
		<string>UIInterfaceOrientationLandscapeRight</string>
	</array>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP"

rm -f "$IPA"
(cd "$WORK/ipa" && zip -qry "$IPA" Payload)
echo "wrote $IPA"
ls -l "$IPA"
