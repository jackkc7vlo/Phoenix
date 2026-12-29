#!/usr/bin/env bash
set -euo pipefail

LOADER="${PLATFORMIO_CORE_DIR:-$HOME/.platformio}/packages/tool-teensy/teensy_loader_cli"
HEX_FILE="${1:?Firmware HEX file required}"

BOOTLOADER_ID="16c0:0478"
MAX_RETRIES=3

if [ ! -x "$LOADER" ]; then
    echo "ERROR: Teensy loader not found: $LOADER"
    exit 1
fi

if [ ! -f "$HEX_FILE" ]; then
    echo "ERROR: Firmware file not found: $HEX_FILE"
    exit 1
fi

bootloader_present() {
    lsusb -d "$BOOTLOADER_ID" | grep -q "$BOOTLOADER_ID"
}

wait_for_bootloader() {
    for ((i=0; i<40; i++)); do
        if bootloader_present; then
            return 0
        fi
        sleep 0.25
    done
    return 1
}

echo "========================================"
echo "Phoenix Teensy 4.1 Firmware Upload"
echo "Firmware: $HEX_FILE"
echo "========================================"

for ((attempt=1; attempt<=MAX_RETRIES; attempt++)); do

    echo "Upload attempt $attempt of $MAX_RETRIES"

    if ! bootloader_present; then

        echo "Searching for Teensy serial port..."

        for port in /dev/serial/by-id/usb-Teensyduino_*-if00; do
            [ -e "$port" ] || continue

            echo "Rebooting Teensy through $port"

            stty -F "$port" 134 || true

            if wait_for_bootloader; then
                break
            fi
        done
    fi

    if bootloader_present; then

        echo "HalfKay bootloader detected."

        sleep 1

        if timeout 60s "$LOADER" \
            --mcu=imxrt1062 \
            -v \
            "$HEX_FILE"; then

            echo ""
            echo "Firmware upload complete."
            echo "Waiting for Teensy USB serial interface..."

            for ((i=0; i<40; i++)); do
                for port in /dev/serial/by-id/usb-Teensyduino_*-if00; do
                    if [ -c "$port" ]; then
                        echo "Serial interface ready: $port"
                        sleep 0.5
                        exit 0
                fi
                done

                sleep 0.25
            done

            echo "WARNING: USB serial interface did not appear."

            exit 0
        fi

    else
        echo "Bootloader not detected."
    fi

    sleep 2
done

echo ""
echo "ERROR: Unable to program Teensy."
echo "Check USB connection and permissions."
echo "Manual programming mode may be required."
exit 1
