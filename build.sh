#!/bin/bash
set -eu
cd "$(dirname "$0")"
dest=TokenTrot.app/Contents
rm -rf TokenTrot.app
mkdir -p "$dest/MacOS" "$dest/Resources"
cp AppIcon.icns "$dest/Resources/AppIcon.icns"
sips -s format png -Z 128 AppIcon.icns --out "$dest/Resources/AppIcon.png" >/dev/null

icon_name_entry=""
if xcrun --find actool >/dev/null 2>&1; then
    tmp_assets=$(mktemp -d)
    trap 'rm -rf "$tmp_assets"' EXIT
    iconset="$tmp_assets/AppIcon.iconset"
    appiconset="$tmp_assets/Assets.xcassets/AppIcon.appiconset"
    mkdir -p "$appiconset"
    iconutil -c iconset AppIcon.icns -o "$iconset"
    cp "$iconset"/*.png "$appiconset/"
    cat > "$appiconset/Contents.json" <<'JSON'
{
  "images": [
    {"idiom":"mac","size":"16x16","scale":"1x","filename":"icon_16x16.png"},
    {"idiom":"mac","size":"16x16","scale":"2x","filename":"icon_16x16@2x.png"},
    {"idiom":"mac","size":"32x32","scale":"1x","filename":"icon_32x32.png"},
    {"idiom":"mac","size":"32x32","scale":"2x","filename":"icon_32x32@2x.png"},
    {"idiom":"mac","size":"128x128","scale":"1x","filename":"icon_128x128.png"},
    {"idiom":"mac","size":"128x128","scale":"2x","filename":"icon_128x128@2x.png"},
    {"idiom":"mac","size":"256x256","scale":"1x","filename":"icon_256x256.png"},
    {"idiom":"mac","size":"256x256","scale":"2x","filename":"icon_256x256@2x.png"},
    {"idiom":"mac","size":"512x512","scale":"1x","filename":"icon_512x512.png"},
    {"idiom":"mac","size":"512x512","scale":"2x","filename":"icon_512x512@2x.png"}
  ],
  "info": {"version":1,"author":"xcode"}
}
JSON
    if xcrun actool "$tmp_assets/Assets.xcassets" \
        --compile "$dest/Resources" \
        --platform macosx \
        --minimum-deployment-target 13.0 \
        --app-icon AppIcon \
        --output-partial-info-plist "$tmp_assets/partial.plist" >/dev/null 2>&1; then
        icon_name_entry="<key>CFBundleIconName</key><string>AppIcon</string>"
    fi
fi

cat > "$dest/Info.plist" <<XML
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
<key>CFBundleIdentifier</key><string>dev.sunmoo.TokenTrot</string>
<key>CFBundleExecutable</key><string>TokenTrot</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
${icon_name_entry}
<key>CFBundleName</key><string>TokenTrot</string>
<key>CFBundleDisplayName</key><string>TokenTrot</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.2.0</string>
<key>CFBundleVersion</key><string>7</string>
<key>LSUIElement</key><true/>
</dict></plist>
XML
swiftc -O Meter.swift Settings.swift History.swift Insights.swift Advisor.swift Alerts.swift -o "$dest/MacOS/TokenTrot"
touch TokenTrot.app
codesign --force --deep -s - TokenTrot.app
"$dest/MacOS/TokenTrot" --check
