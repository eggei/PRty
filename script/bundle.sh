#!/usr/bin/env bash
# Builds ".build/PRty.app": a release build for Apple silicon and Intel with an icon, signed
# ad hoc so macOS runs it on this machine. It needs Xcode 16 or newer. script/check.sh has to pass first.
#
# It is signed with the hardened runtime, so other programs can't load their code into it
# (rule 7 in SECURITY.md). Its one entitlement, in script/PRty.entitlements, lets Chat drive
# the terminal with AppleScript.
#
#   script/bundle.sh            build the bundle
#   script/bundle.sh --install  also copy it to /Applications
#
# Set VERSION (x.y.z) to the version to build. Set RELEASE=1 only for a published release:
# it lets the app update itself. Builds from source never do.
# Set SIGN_IDENTITY to a Developer ID to sign for other machines (notarizing is up to you).
# Set BUNDLE_ID to change the bundle identifier.
set -euo pipefail

cd "$(dirname "$0")/.."
NAME="PRty"
BINARY=prty
BUNDLE_ID=${BUNDLE_ID:-io.github.eggei.prty}
SIGN_IDENTITY=${SIGN_IDENTITY:--}
VERSION=${VERSION:-0.1.0}
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "VERSION must look like 1.2.3, not $VERSION" >&2; exit 1; }
UPDATES=$([[ "${RELEASE:-}" == 1 ]] && echo true || echo false)
APP=".build/$NAME.app"

script/check.sh

arches=(--arch arm64 --arch x86_64)
swift build -c release "${arches[@]}"
built="$(swift build -c release "${arches[@]}" --show-bin-path)/$BINARY"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Icon: the app draws it once at 1024px, scale it to every size macOS asks for.
"$built" --icon "$work/icon.png"
iconset="$work/$BINARY.iconset"
mkdir "$iconset"
for size in 16 32 128 256 512; do
  sips -z $size $size "$work/icon.png" --out "$iconset/icon_${size}x${size}.png" >/dev/null
  double=$((size * 2))
  sips -z $double $double "$work/icon.png" --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
done

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$built" "$APP/Contents/MacOS/$BINARY"
iconutil -c icns "$iconset" -o "$APP/Contents/Resources/$BINARY.icns"
# "Restart & Install" runs it with /bin/sh. Copied before signing, so the signature covers it.
cp script/install-update.sh "$APP/Contents/Resources/install-update.sh"

# LSUIElement: no Dock icon and no menus, only the notch or the menu bar.
# NSAppleEventsUsageDescription: without it macOS refuses to let Chat control the terminal.
# PRtyUpdates: whether the app looks for and installs new releases.
# PRtyForgetLogin: the app knows --forget-login, which script/uninstall.sh runs.
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>$NAME</string>
  <key>CFBundleDisplayName</key><string>$NAME</string>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleExecutable</key><string>$BINARY</string>
  <key>CFBundleIconFile</key><string>$BINARY</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSAppleEventsUsageDescription</key><string>Chat opens a window in your terminal, and brings it back to the front.</string>
  <key>PRtyUpdates</key><$UPDATES/>
  <key>PRtyForgetLogin</key><true/>
</dict>
</plist>
PLIST

codesign --force --sign "$SIGN_IDENTITY" --timestamp=none --options runtime --entitlements script/PRty.entitlements "$APP"
codesign --verify "$APP"
echo "Built $APP ($VERSION, updates: $UPDATES)"

if [[ "${1:-}" == "--install" ]]; then
  # A running copy would keep the old version on screen.
  osascript -e "if application id \"$BUNDLE_ID\" is running then tell application id \"$BUNDLE_ID\" to quit" >/dev/null 2>&1 || true
  rm -rf "/Applications/$NAME.app"
  cp -R "$APP" /Applications/
  echo "Installed /Applications/$NAME.app"
fi
