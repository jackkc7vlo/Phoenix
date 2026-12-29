#!/usr/bin/env bash

set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

cd "$PROJECT_ROOT"

arduino-cli compile \
    --fqbn teensy:avr:teensy41:usb=serial2,speed=600,opt=o1lto \
    --output-dir build/phoenix \
    code/src/PhoenixSketch/PhoenixSketch.ino

echo ""
echo "Phoenix firmware build complete."
ls -lh build/phoenix/PhoenixSketch.ino.hex
