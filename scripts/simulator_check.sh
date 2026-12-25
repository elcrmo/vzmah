#!/bin/bash
# Builds for a simulator, shows Refleksy as the system keyboard in a normal text
# field (system.png), then runs the gesture tests.
# With [simulator testName] in MESSAGE only that test runs; "none" runs no tests.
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
# On a cold simulator the extension can take minutes to start; until then iOS shows its own keyboard.
for _ in $(seq 24); do pgrep -x RefleksyKeyboard > /dev/null && break; sleep 10; done
sleep 25
echo "keyboard process: $(pgrep -x RefleksyKeyboard || echo none)"
xcrun simctl io "$device" screenshot system.png
for report in ~/Library/Logs/DiagnosticReports/RefleksyKeyboard*; do
  [ -f "$report" ] && echo "crash: $report" && head -c 6000 "$report"
done
only=$(grep -oE '\[simulator [A-Za-z]+\]' <<< "${MESSAGE:-}" | tr -d '[]' | cut -d' ' -f2)
[ "$only" = none ] && exit 0
xcodebuild -project Refleksy.xcodeproj -scheme Refleksy -configuration Release \
  -destination "platform=iOS Simulator,id=$device" -derivedDataPath build \
  ${only:+-only-testing:RefleksyUITests/GestureTests/$only} test-without-building > test.log 2>&1
result=$?
grep -E "error:|Test Case .*(passed|failed)|Executed" test.log | cut -c1-400
exit $result
