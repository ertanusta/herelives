#!/bin/sh
# Builds "dist/Here Lives.app" (Apple silicon + Intel, signed ad hoc), with the terminal tool inside, and the installer DMG.
set -eu
cd "$(dirname "$0")/.."
NAME="Here Lives"
ID=com.ertanusta.herelives
VERSION=$(sed -n 's/^let version = "\(.*\)"/\1/p' Sources/CLI/main.swift)

app="dist/$NAME.app"
rm -rf "$app"
mkdir -p build "$app/Contents/MacOS" "$app/Contents/Helpers" "$app/Contents/Resources"
cp assets/HereLives.icns "$app/Contents/Resources/"
pids=""
compile() { # output, architecture, sources
  out=$1 arch=$2; shift 2
  swiftc -swift-version 6 -Osize -whole-module-optimization -target "$arch-apple-macos13.0" "$@" -o "build/$out-$arch" &
  pids="$pids $!"
}
for arch in arm64 x86_64; do
  compile app "$arch" Sources/Core/*.swift Sources/Scene/*.swift Sources/App/*.swift
  compile tool "$arch" Sources/Core/*.swift Sources/Scene/*.swift Sources/CLI/*.swift
done
for pid in $pids; do wait "$pid"; done
lipo -create build/app-arm64 build/app-x86_64 -output "$app/Contents/MacOS/$NAME"
lipo -create build/tool-arm64 build/tool-x86_64 -output "$app/Contents/Helpers/herelives"
strip -x "$app/Contents/MacOS/$NAME" "$app/Contents/Helpers/herelives" 2>/dev/null
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>$NAME</string>
  <key>CFBundleIconFile</key><string>HereLives</string>
  <key>CFBundleIdentifier</key><string>$ID</string>
  <key>CFBundleName</key><string>$NAME</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$app/Contents/Helpers/herelives"
codesign --force --sign - "$app"

# To install, drag the app onto the Applications folder.
dmg="dist/HereLives-$VERSION.dmg"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
ditto "$app" "$stage/$NAME.app"
ln -s /Applications "$stage/Applications"
hdiutil create -quiet -ov -volname "$NAME $VERSION" -srcfolder "$stage" -format UDZO "$dmg"
echo "Ready: $app and $dmg"
