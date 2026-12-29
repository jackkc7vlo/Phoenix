#!/usr/bin/env bash

set -euo pipefail

echo "========================================"
echo "Phoenix T41 Linux Host Setup"
echo "========================================"

# Prevent accidental execution inside Docker
if [ -f /.dockerenv ]; then
    echo "ERROR: Run this script on the Linux host,"
    echo "not inside the development container."
    exit 1
fi

# Check required host applications
for tool in git code docker; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "ERROR: Required application missing: $tool"
        exit 1
    fi
done

echo "=== Installing host dependencies ==="

sudo apt-get update

sudo apt-get install -y \
    curl \
    ca-certificates \
    openssh-client \
    usbutils \
    udev \
    jq \
    tree

echo "=== Configuring Docker service ==="

sudo systemctl enable --now docker

echo "=== Configuring user permissions ==="

sudo usermod -aG docker,dialout "$USER"

echo "=== Installing Teensy USB rules ==="

sudo curl -fsSL \
    https://www.pjrc.com/teensy/00-teensy.rules \
    -o /etc/udev/rules.d/00-teensy.rules

sudo tee /etc/udev/rules.d/99-teensy-local.rules \
    > /dev/null <<'RULES'
# Teensy HalfKay bootloader access
SUBSYSTEM=="usb", ATTR{idVendor}=="16c0", ATTR{idProduct}=="0478", MODE="0666"
RULES

sudo udevadm control --reload-rules
sudo udevadm trigger

echo "=== Installing VS Code extensions ==="

code --install-extension ms-vscode-remote.remote-containers
code --install-extension ms-vscode.cpptools
code --install-extension ms-vscode.cmake-tools
code --install-extension platformio.platformio-ide
code --install-extension eamodio.gitlens
code --install-extension anthropic.claude-code

echo ""
echo "========================================"
echo "Phoenix host configuration complete"
echo "========================================"
echo ""
echo "Log out and back in, or reboot."
echo "Reconnect the Teensy USB cable."
echo "Open Phoenix in VS Code."
echo "Select Dev Containers: Reopen in Container."
