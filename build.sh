#!/bin/zsh
# Builds Brim.app into ./build and signs it ad hoc.
set -e
cd "${0:A:h}"
swift build -c release --arch arm64 --arch x86_64
BIN=.build/apple/Products/Release/Brim
APP=build/Brim.app
mkdir -p $APP/Contents/MacOS $APP/Contents/Resources
cp $BIN $APP/Contents/MacOS/Brim
cp Resources/Brim.icns $APP/Contents/Resources/Brim.icns
cat > $APP/Contents/Info.plist <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>app.brim.Brim</string>
  <key>CFBundleName</key><string>Brim</string>
  <key>CFBundleDisplayName</key><string>Brim</string>
  <key>CFBundleExecutable</key><string>Brim</string>
  <key>CFBundleIconFile</key><string>Brim</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSAppleEventsUsageDescription</key><string>Brim reads what Music or Spotify is playing and controls playback from the notch.</string>
  <key>NSCalendarsFullAccessUsageDescription</key><string>Brim shows your next events on the Home screen.</string>
  <key>NSCameraUsageDescription</key><string>Brim uses the camera to recognise your face and unlock your Vault. Frames stay on this Mac.</string>
  <key>NSCalendarsUsageDescription</key><string>Brim shows your next events on the Home screen.</string>
</dict>
</plist>
PLIST
codesign --force --deep --sign - $APP
echo "built $PWD/$APP"
