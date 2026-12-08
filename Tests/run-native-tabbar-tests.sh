#!/bin/bash
set -euo pipefail

# Own a disposable simulator; never boot, erase or delete the user's existing device.
test_dir="$(mktemp -d "${TMPDIR:-/tmp}/ytmu-native-tests.XXXXXX")"
device=""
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
xcrun --sdk iphonesimulator clang -arch "$(uname -m)" -mios-simulator-version-min=16.0 \
    -isysroot "$sdk" -fobjc-arc -fblocks -Wall -Wextra -Wno-unused-parameter \
    -framework UIKit -framework Foundation -framework CoreGraphics Tests/native_tab_bar_integration.m \
    -o "$test_dir/native-tabbar-integration"
codesign --force --sign - "$test_dir/native-tabbar-integration"
device="$(xcrun simctl create 'YTMU Native Tab Tests' 'iPhone 16' "$runtime")"
xcrun simctl boot "$device"
xcrun simctl bootstatus "$device" -b
xcrun simctl spawn "$device" "$test_dir/native-tabbar-integration"
