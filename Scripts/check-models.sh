#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=$(mktemp -d)
trap 'rm -rf "$OUT"' EXIT
swiftc -swift-version 6 ToneMixer/Models/PitchMath.swift ToneMixer/Models/SoundProfile.swift ToneMixer/Models/MixSettings.swift Tests/PitchMathChecks.swift -o "$OUT/check-models"
"$OUT/check-models"
