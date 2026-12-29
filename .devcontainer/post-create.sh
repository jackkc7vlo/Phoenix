#!/usr/bin/env bash

set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJECT_ROOT"

echo "========================================"
echo "Configuring Phoenix development container"
echo "========================================"

# Correct persistent volume permissions
sudo chown -R "$(id -u):$(id -g)" \
    "$HOME/.platformio" \
    "$HOME/.arduino15" \
    "$HOME/Arduino" \
    "$HOME/.claude"

# Restore existing Arduino libraries if necessary
if [ ! -d "$HOME/Arduino/libraries" ] &&
   [ -d "$HOME/.arduino15/container-backup/Arduino" ]; then
    echo "Restoring Arduino libraries..."
    cp -a "$HOME/.arduino15/container-backup/Arduino/." \
          "$HOME/Arduino/"
fi

# Preserve Claude configuration in persistent storage
CLAUDE_CONFIG="$HOME/.claude/container-config.json"

if [ ! -f "$CLAUDE_CONFIG" ]; then
    if [ -f "$HOME/.claude.json" ]; then
        cp -p "$HOME/.claude.json" "$CLAUDE_CONFIG"
    elif [ -f "$HOME/.claude/container-backup/claude.json" ]; then
        cp -p "$HOME/.claude/container-backup/claude.json" \
              "$CLAUDE_CONFIG"
    else
        echo '{}' > "$CLAUDE_CONFIG"
    fi
fi

chmod 600 "$CLAUDE_CONFIG"

if [ ! -L "$HOME/.claude.json" ]; then
    rm -f "$HOME/.claude.json"
    ln -s "$CLAUDE_CONFIG" "$HOME/.claude.json"
fi

# Install Claude Code if necessary
if [ ! -x "$HOME/.local/bin/claude" ]; then
    echo "Installing Claude Code..."
    curl -fsSL https://claude.ai/install.sh | bash
fi

# Configure terminal PATH
if ! grep -qF '# Phoenix local tools' "$HOME/.bashrc"; then
    cat >> "$HOME/.bashrc" <<'BASHRC'

# Phoenix local tools
export PATH="$HOME/.local/bin:/opt/venv/bin:$PATH"
BASHRC
fi

export PATH="$HOME/.local/bin:/opt/venv/bin:$PATH"

# Install firmware dependencies
bash .devcontainer/setup-firmware.sh

echo ""
echo "=== Development tool versions ==="

git --version
python3 --version
pio --version
arduino-cli version
cmake --version
g++ --version
claude --version

echo ""
echo "========================================"
echo "Phoenix development container is ready"
echo "========================================"
