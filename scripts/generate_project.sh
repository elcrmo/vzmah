#!/bin/bash
# Creates Refleksy.xcodeproj with a pinned XcodeGen.
set -eu
tools=$(mktemp -d)
curl -fsSL -o "$tools/xcodegen.zip" https://github.com/yonaskolb/XcodeGen/releases/download/2.44.1/xcodegen.zip
unzip -q "$tools/xcodegen.zip" -d "$tools"
"$tools/xcodegen/bin/xcodegen" generate
