#!/bin/zsh
# Builds "Agent Widget.app" into build/ and installs it into ~/Applications.
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release
APP="build/Agent Widget.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/AgentWidget "$APP/Contents/MacOS/AgentWidget"
cp -R Sources/AgentWidget/Icons "$APP/Contents/Resources/Icons"
# The app icon is Mochi. To redraw it: .build/release/AgentWidget --app-icon /tmp/aw && iconutil -c icns /tmp/aw/AppIcon.iconset -o art/AppIcon.icns
cp art/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Agent Widget</string>
  <key>CFBundleDisplayName</key><string>Agent Widget</string>
  <key>CFBundleIdentifier</key><string>com.theappmechanic.agentwidget</string>
  <key>CFBundleExecutable</key><string>AgentWidget</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
# Signs with your Apple Development identity if you have one, so macOS keeps the app's settings (like Open at login) across rebuilds; ad hoc otherwise.
# No Apple Development identity (most Macs): sign ad hoc instead. `|| true` keeps set -e from stopping here.
ID=$(security find-identity -p codesigning -v 2>/dev/null | grep -m1 "Apple Development" | awk '{print $2}' || true)
codesign --force --sign "${ID:--}" "$APP"
mkdir -p ~/Applications
rm -rf ~/Applications/"Agent Widget.app"
cp -R "$APP" ~/Applications/
echo "Installed ~/Applications/Agent Widget.app"
