#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
# Compile both app and embedded WidgetKit extension without modifying signing.
xcodebuild -project ToneMixer.xcodeproj -scheme ToneMixer -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build
