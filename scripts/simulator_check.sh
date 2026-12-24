#!/bin/bash
# Runs the app in a simulator and saves screenshots:
#   screenshot.png  the app's own try-out field
#   system.png      a normal text field with Refleksy as the system keyboard
# Crash reports and the keyboard's log go to simulator-logs/.
set -u
bundle=app.refleksy.keyboard
app=$1
mkdir -p simulator-logs
runtime=$(xcrun simctl list runtimes available | grep -oE 'com\.apple\.CoreSimulator\.SimRuntime\.iOS-[0-9-]+' | sort -V | tail -n 1)
device=$(xcrun simctl list devices available -j | python3 -c "
import json, sys
print(next(d['udid'] for d in json.load(sys.stdin)['devices']['$runtime'] if d['name'].startswith('iPhone')))")
echo "runtime $runtime, device $device"
defaults write com.apple.iphonesimulator ConnectHardwareKeyboard -bool false
xcrun simctl bootstatus "$device" -b >/dev/null
xcrun simctl install "$device" "$app"
xcrun simctl launch "$device" $bundle
sleep 15
xcrun simctl io "$device" screenshot screenshot.png
xcrun simctl terminate "$device" $bundle
xcrun simctl spawn "$device" defaults write -g AppleKeyboards -array $bundle.extension
xcrun simctl spawn "$device" defaults write -g AppleKeyboardsExpanded -int 1
xcrun simctl launch "$device" $bundle --system-keyboard
sleep 15
xcrun simctl io "$device" screenshot system.png
xcrun simctl spawn "$device" log show --last 2m --style compact \
  --predicate 'process == "RefleksyKeyboard" OR eventMessage CONTAINS "refleksy"' > simulator-logs/keyboard.log 2>&1
find ~/Library/Logs/DiagnosticReports -name 'Refleksy*' -exec cp {} simulator-logs/ \;
pid=$(pgrep -x RefleksyKeyboard | tail -n 1)
[ -n "$pid" ] && sample "$pid" 2 -file simulator-logs/sample.txt >/dev/null 2>&1
ls -l simulator-logs
echo "running: $(xcrun simctl spawn "$device" launchctl list | grep -i refleksy)"
grep -iE 'error|fault|exception|crash|constraint' simulator-logs/keyboard.log | cut -c1-300 | head -n 40
for report in simulator-logs/*.ips; do [ -f "$report" ] && head -c 6000 "$report"; done
exit 0
