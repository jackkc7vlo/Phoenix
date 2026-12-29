#!/usr/bin/env bash

set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJECT_ROOT"

echo "========================================"
echo "Installing Phoenix firmware dependencies"
echo "========================================"

# Configure Arduino CLI
arduino-cli config set library.enable_unsafe_install true

TEENSY_URL="https://www.pjrc.com/teensy/package_teensy_index.json"

if ! arduino-cli config dump | grep -Fq "$TEENSY_URL"; then
    arduino-cli config add board_manager.additional_urls "$TEENSY_URL"
fi

# Install Teensyduino
arduino-cli core update-index
arduino-cli core install teensy:avr@1.62.0

# Install Arduino libraries
arduino-cli lib update-index

arduino-cli lib install "ArduinoJson@7.4.3"
arduino-cli lib install "Adafruit BusIO@1.17.4"
arduino-cli lib install "Adafruit MCP23017 Arduino Library@2.3.2"

# Install OpenAudio only if missing
if [ ! -f "$HOME/Arduino/libraries/OpenAudio_ArduinoLibrary/OpenAudio_ArduinoLibrary.h" ]; then
    arduino-cli lib install --git-url \
        https://github.com/chipaudette/OpenAudio_ArduinoLibrary.git
fi

# Prepare OpenAudio for PlatformIO
bash scripts/prepare-openaudio.sh

# Install PlatformIO Teensy support
pio pkg install --global --platform "teensy@6.1.0"

echo ""
echo "=== Installed Arduino cores ==="
arduino-cli core list

echo ""
echo "=== Installed Arduino libraries ==="
arduino-cli lib list

echo ""
echo "=== Installed PlatformIO packages ==="
pio pkg list --global

echo ""
echo "========================================"
echo "Firmware dependency installation complete"
echo "========================================"
