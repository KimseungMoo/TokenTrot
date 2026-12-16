#!/bin/bash
set -eu
cd "$(dirname "$0")"
dest=TokenTrot.app/Contents
mkdir -p "$dest/MacOS" "$dest/Resources"
cp AppIcon.icns "$dest/Resources/"
sips -s format png -Z 128 AppIcon.icns --out "$dest/Resources/AppIcon.png" >/dev/null
cat > "$dest/Info.plist" <<'XML'
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.sunmoo.TokenTrot</string>
<key>CFBundleExecutable</key><string>TokenTrot</string>
<key>CFBundleIconFile</key><string>AppIcon.icns</string>
<key>CFBundleName</key><string>TokenTrot</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>6</string>
<key>LSUIElement</key><true/>
</dict></plist>
XML
swiftc -O Meter.swift Settings.swift History.swift Insights.swift Advisor.swift Alerts.swift -o "$dest/MacOS/TokenTrot"
touch TokenTrot.app
codesign --force -s - TokenTrot.app
"$dest/MacOS/TokenTrot" --check
