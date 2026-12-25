#!/bin/bash
# Builds for a simulator, shows Refleksy as the system keyboard in a normal text
# field (system.png) if CHECKS_SYSTEM is true, then runs the gesture tests named in TESTS.
set -u
bundle=app.refleksy.keyboard
runtime=$(xcrun simctl list runtimes available | grep -oE 'com\.apple\.CoreSimulator\.SimRuntime\.iOS-[0-9-]+' | sort -V | tail -n 1)
device=$(xcrun simctl list devices available -j | python3 -c "
import json, sys
print(next(d['udid'] for d in json.load(sys.stdin)['devices']['$runtime'] if d['name'].startswith('iPhone')))")
echo "runtime $runtime, device $device"
defaults write com.apple.iphonesimulator ConnectHardwareKeyboard -bool false
xcodebuild -project Refleksy.xcodeproj -scheme Refleksy -configuration Release \
  -destination "platform=iOS Simulator,id=$device" -derivedDataPath build \
  CODE_SIGN_IDENTITY=- build-for-testing > build.log 2>&1 || { grep -E 'error:' build.log; tail -n 20 build.log; exit 1; }
# Booting while Xcode compiles leaves a simulator that misses touches for minutes.
xcrun simctl boot "$device"
xcrun simctl bootstatus "$device" -b > /dev/null
xcrun simctl install "$device" build/Build/Products/Release-iphonesimulator/Refleksy.app
if [ "${CHECKS_SYSTEM:-}" = true ]; then
  xcrun simctl spawn "$device" defaults write -g AppleKeyboards -array $bundle.extension
  xcrun simctl spawn "$device" defaults write -g AppleKeyboardsExpanded -int 1
  xcrun simctl launch "$device" $bundle --system-keyboard
  # On a cold simulator the extension can take minutes to start; until then iOS shows its own keyboard.
  for _ in $(seq 24); do pgrep -x RefleksyKeyboard > /dev/null && break; sleep 10; done
  sleep 25
  echo "keyboard process: $(pgrep -x RefleksyKeyboard || echo none)"
  xcrun simctl io "$device" screenshot system.png
  # A new version installed over the old one must keep the keyboard's words and settings.
  containers=~/Library/Developer/CoreSimulator/Devices/$device/data/Containers/Data/PluginKitPlugin
  for folder in "$containers"/*/; do
    grep -aq "$bundle.extension" "$folder"/.com.apple.mobile_container_manager.metadata.plist || continue
    echo "keyboard container before: $folder: $(ls "$folder" | tr '\n' ' ')"
    echo '{"проверка":1}' > "$folder/Documents/words-check.json"
  done
  xcrun simctl install "$device" build/Build/Products/Release-iphonesimulator/Refleksy.app
  xcrun simctl launch "$device" $bundle --system-keyboard
  sleep 15
  kept=$(ls "$containers"/*/Documents/words-check.json 2>/dev/null)
  echo "words after an update: ${kept:-LOST}"
  for report in ~/Library/Logs/DiagnosticReports/RefleksyKeyboard*; do
    [ -f "$report" ] && echo "crash: $report" && head -c 6000 "$report"
  done
fi
only=()
for test in $TESTS; do only+=("-only-testing:RefleksyUITests/GestureTests/$test"); done
run_tests() {
  # A second try, because the first touches after a cold start can still get lost.
  xcodebuild -project Refleksy.xcodeproj -scheme Refleksy -configuration Release \
    -destination "platform=iOS Simulator,id=$device" -derivedDataPath build \
    "${only[@]}" -retry-tests-on-failure -test-iterations 2 test-without-building > test.log 2>&1
}
run_tests
result=$?
# On a slow machine iOS may kill the test app before the first test. By then the simulator is warm.
if [ $result -ne 0 ] && ! grep -q "Test Case .*started" test.log; then
  echo "no test has started, trying again"
  run_tests
  result=$?
fi
grep -E "error:|Test Case .*(passed|failed)|Executed" test.log | cut -c1-400
exit $result
