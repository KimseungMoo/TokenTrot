#!/bin/bash
set -eu
cd "$(dirname "$0")"
dest=TokenTrot.app/Contents
mkdir -p "$dest/MacOS" "$dest/Resources"
cp AppIcon.icns "$dest/Resources/"
cat > "$dest/Info.plist" <<'XML'
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.sunmoo.TokenTrot</string>
<key>CFBundleExecutable</key><string>TokenTrot</string>
<key>CFBundleIconFile</key><string>AppIcon.icns</string>
<key>CFBundleName</key><string>TokenTrot</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSUIElement</key><true/>
</dict></plist>
XML
swiftc -O Meter.swift Settings.swift History.swift Insights.swift Advisor.swift Alerts.swift -o "$dest/MacOS/TokenTrot"
codesign --force -s - TokenTrot.app
"$dest/MacOS/TokenTrot" --check
