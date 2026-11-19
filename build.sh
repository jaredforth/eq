#!/bin/sh
# Builds build/Eq.app; run with `open build/Eq.app`.
set -e
cd "$(dirname "$0")"
app=build/Eq.app
rm -rf "$app" && mkdir -p "$app/Contents/MacOS"
swiftc -O -parse-as-library Eq/*.swift -o "$app/Contents/MacOS/Eq"
# App icon: render Logo to a PNG, then build the .icns from resized copies.
t=$(mktemp -d); mkdir "$t/i.iconset"
swiftc tools/main.swift Eq/Logo.swift -o "$t/icon"
"$t/icon" "$t/1024.png"
for s in 16 32 128 256 512; do
  sips -z $s $s "$t/1024.png" --out "$t/i.iconset/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) "$t/1024.png" --out "$t/i.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
mkdir -p "$app/Contents/Resources" && iconutil -c icns "$t/i.iconset" -o "$app/Contents/Resources/Eq.icns"
cp "$t/1024.png" build/icon.png; rm -rf "$t"
cat > "$app/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleName</key><string>EQ</string><key>CFBundleDisplayName</key><string>EQ</string>
<key>CFBundleIdentifier</key><string>dev.jaredforth.eq</string>
<key>CFBundleExecutable</key><string>Eq</string>
<key>CFBundleIconFile</key><string>Eq</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSMinimumSystemVersion</key><string>14.2</string>
<key>NSAudioCaptureUsageDescription</key><string>EQ filters system audio to apply the equalizer.</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
P
# Set SIGN_ID to a stable code-signing identity so macOS remembers the audio permission across rebuilds (ad-hoc changes every build).
codesign --force -s "${SIGN_ID:--}" "$app" 2>/dev/null
