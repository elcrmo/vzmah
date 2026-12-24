#!/bin/bash
# Builds for a simulator, shows Refleksy as the system keyboard in a normal text
# field (system.png), then runs the gesture tests. $1 is the release to attach to.
set -u
bundle=app.refleksy.keyboard
runtime=$(xcrun simctl list runtimes available | grep -oE 'com\.apple\.CoreSimulator\.SimRuntime\.iOS-[0-9-]+' | sort -V | tail -n 1)
device=$(xcrun simctl list devices available -j | python3 -c "
import json, sys
print(next(d['udid'] for d in json.load(sys.stdin)['devices']['$runtime'] if d['name'].startswith('iPhone')))")
echo "runtime $runtime, device $device"
defaults write com.apple.iphonesimulator ConnectHardwareKeyboard -bool false
xcrun simctl boot "$device"
xcodebuild -project Refleksy.xcodeproj -scheme Refleksy -configuration Release \
  -destination "platform=iOS Simulator,id=$device" -derivedDataPath build \
  CODE_SIGN_IDENTITY=- build-for-testing > build.log 2>&1 || { grep -E 'error:' build.log; tail -n 20 build.log; exit 1; }
xcrun simctl bootstatus "$device" -b > /dev/null
xcrun simctl install "$device" build/Build/Products/Release-iphonesimulator/Refleksy.app
xcrun simctl spawn "$device" defaults write -g AppleKeyboards -array $bundle.extension
xcrun simctl spawn "$device" defaults write -g AppleKeyboardsExpanded -int 1
xcrun simctl launch "$device" $bundle --system-keyboard
sleep 25
xcrun simctl io "$device" screenshot system.png
gh release upload "$1" system.png
pid=$(pgrep -x RefleksyKeyboard | tail -n 1)
echo "keyboard process: ${pid:-none}"
[ -n "$pid" ] && sample "$pid" 1 -file sample.txt > /dev/null 2>&1 && gh release upload "$1" sample.txt
xcodebuild -project Refleksy.xcodeproj -scheme Refleksy -configuration Release \
  -destination "platform=iOS Simulator,id=$device" -derivedDataPath build \
  test-without-building > test.log 2>&1
result=$?
grep -E "error:|Test Case .*(passed|failed)|Executed" test.log | cut -c1-400
gh release upload "$1" test.log
exit $result
