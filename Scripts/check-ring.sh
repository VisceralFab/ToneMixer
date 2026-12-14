#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=$(mktemp -d)
trap 'rm -rf "$OUT"' EXIT
# Portable structure mock is used only for this test on any OS.
cc -std=c11 -Wall -Wextra -Werror -I Tests/PortableCoreAudio -I ToneMixer/Services/Audio ToneMixer/Services/Audio/PCMQueue.c Tests/PCMQueueChecks.c -lm -o "$OUT/check-ring"
"$OUT/check-ring"
