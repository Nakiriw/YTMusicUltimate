#!/bin/bash
set -euo pipefail

# Own a disposable simulator; never boot, erase or delete the user's existing device.
test_dir="$(mktemp -d "${TMPDIR:-/tmp}/ytmu-native-tests.XXXXXX")"
device=""
app_dir="$test_dir/NativeTabBarTests.app"
bundle_id="dev.ytmu.NativeTabBarTests"
cleanup() {
    if [[ -n "$device" ]]; then
        xcrun simctl shutdown "$device" >/dev/null 2>&1 || true
        xcrun simctl delete "$device" >/dev/null 2>&1 || true
    fi
    rm -rf "$test_dir"
}
trap cleanup EXIT

runtime="$(xcrun simctl list runtimes -j | python3 -c 'import json,sys; r=[r for r in json.load(sys.stdin)["runtimes"] if r.get("isAvailable") and ".iOS-" in r["identifier"]]; r.sort(key=lambda r:tuple(map(int,r["version"].split(".")))); print(r[-1]["identifier"])')"
sdk="$(xcrun --sdk iphonesimulator --show-sdk-path)"
mkdir -p "$app_dir"
cat > "$app_dir/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>dev.ytmu.NativeTabBarTests</string>
<key>CFBundleExecutable</key><string>native-tabbar-integration</string>
<key>CFBundleName</key><string>NativeTabBarTests</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>MinimumOSVersion</key><string>16.0</string>
<key>LSRequiresIPhoneOS</key><true/>
<key>UIDeviceFamily</key><array><integer>1</integer></array>
<key>UILaunchScreen</key><dict/>
<key>UIApplicationSceneManifest</key><dict>
<key>UIApplicationSupportsMultipleScenes</key><false/>
<key>UISceneConfigurations</key><dict>
<key>UIWindowSceneSessionRoleApplication</key><array><dict>
<key>UISceneConfigurationName</key><string>Default</string>
<key>UISceneDelegateClassName</key><string>NativeTabBarTestSceneDelegate</string>
</dict></array>
</dict></dict>
</dict></plist>
PLIST
xcrun --sdk iphonesimulator clang -arch "$(uname -m)" -mios-simulator-version-min=16.0 \
    -isysroot "$sdk" -fobjc-arc -fblocks -Wall -Wextra -Wno-unused-parameter \
    -framework UIKit -framework Foundation -framework CoreGraphics Tests/native_tab_bar_integration.m \
    -o "$app_dir/native-tabbar-integration"
codesign --force --sign - "$app_dir"
device="$(xcrun simctl create 'YTMU Native Tab Tests' 'iPhone 16' "$runtime")"
xcrun simctl boot "$device"
xcrun simctl bootstatus "$device" -b
xcrun simctl install "$device" "$app_dir"
# A console-launched app provides UIApplicationMain and the UIKit action dispatcher.
# Require the success marker too: simctl's launch status alone is not the test verdict.
xcrun simctl launch --console "$device" "$bundle_id" 2>&1 | tee "$test_dir/results.log"
grep -Eq '^Native tab bar UIKit integration: [0-9]+ checks passed' "$test_dir/results.log"
