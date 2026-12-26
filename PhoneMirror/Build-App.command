#!/bin/bash
# PhoneMirror Pro by DreamsAppDev - https://dreamsappdev.com
# Sirf app banata hai. Zaroori tools (scrcpy + adb) app pehli dafa khulne par
# khud download aur install kar legi, progress ke saath.
cd "$(dirname "$0")"
mkdir -p PhoneMirror.app/Contents/MacOS
cat > PhoneMirror.app/Contents/Info.plist <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>PhoneMirror</string>
<key>CFBundleExecutable</key><string>PhoneMirror</string>
<key>CFBundleIdentifier</key><string>com.dreamsappdev.phonemirror</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>NSHumanReadableCopyright</key><string>Developed by DreamsAppDev - dreamsappdev.com</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
echo "App ban rahi hai, 1 minute lagega..."
swiftc -O -o PhoneMirror.app/Contents/MacOS/PhoneMirror PhoneMirrorApp.swift && echo "Ho gaya! PhoneMirror.app khul rahi hai." && open PhoneMirror.app || echo "Build fail. Xcode Command Line Tools chahiye: xcode-select --install"
