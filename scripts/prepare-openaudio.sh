#!/usr/bin/env bash

set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

SOURCE="$HOME/Arduino/libraries/OpenAudio_ArduinoLibrary"
DEST="$PROJECT_ROOT/.pio-local-libs/OpenAudio_ArduinoLibrary"

if [ ! -f "$SOURCE/OpenAudio_ArduinoLibrary.h" ]; then
    echo "ERROR: Arduino OpenAudio library not found."
    exit 1
fi

mkdir -p "$DEST"

cp -a "$SOURCE/." "$DEST/"

cat > "$DEST/library.json" <<'JSON'
{
    "name": "OpenAudio_ArduinoLibrary",
    "version": "0.0.0",
    "description": "PlatformIO-compatible OpenAudio library",
    "frameworks": "arduino",
    "platforms": "teensy",
    "build": {
        "srcDir": ".",
        "includeDir": ".",
        "srcFilter": [
            "+<*>",
            "-<extras/>",
            "-<examples/>",
            "-<docs/>",
            "-<gui/>",
            "-<test/>",
            "-<tests/>"
        ]
    }
}
JSON

echo "OpenAudio library prepared for PlatformIO."
echo "Location: $DEST"
