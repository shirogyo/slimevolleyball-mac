#!/bin/bash
# Builds "Slime Volleyball.app" next to this script. Requires Xcode command line tools.
set -e
cd "$(dirname "$0")"

APP="Slime Volleyball.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"

swiftc -O main.swift -o "$APP/Contents/MacOS/SlimeVolleyball" -framework Cocoa

# App icon (optional: if AppIcon.icns isn't next to this script the app just gets the default icon)
mkdir -p "$APP/Contents/Resources"
if [ -f AppIcon.icns ]; then
    cp AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
else
    echo "Note: AppIcon.icns not found - building without a custom icon."
fi

cat > "$APP/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Slime Volleyball</string>
    <key>CFBundleExecutable</key><string>SlimeVolleyball</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleIdentifier</key><string>local.slimevolleyball</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>11.0</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
EOF

echo "Built: $APP"
open "$APP"
