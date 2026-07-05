#!/bin/bash
# ─────────────────────────────────────────────────────────────────
# Downloads Sorter — One-time installer
# Run this once in Terminal:  bash ~/Downloads/install.sh
# ─────────────────────────────────────────────────────────────────

set -e

SCRIPT_SRC="$HOME/Downloads/downloads_sorter.py"
SCRIPT_DEST="$HOME/Library/Application Support/DownloadsSorter/downloads_sorter.py"
PLIST_PATH="$HOME/Library/LaunchAgents/com.dakshjain.downloadssorter.plist"
PLIST_LABEL="com.dakshjain.downloadssorter"

echo ""
echo "=== Downloads Sorter Installer ==="
echo ""

# 1. Install watchdog
echo "[1/4] Installing watchdog Python library..."
pip3 install --user watchdog --quiet
echo "      Done."

# 2. Copy script to a permanent home (not Downloads, since we sort Downloads)
echo "[2/4] Installing sorter script..."
mkdir -p "$HOME/Library/Application Support/DownloadsSorter"
cp "$SCRIPT_SRC" "$SCRIPT_DEST"
chmod +x "$SCRIPT_DEST"
echo "      Script installed to: $SCRIPT_DEST"

# 3. Write the launchd plist
echo "[3/4] Creating launchd agent..."
PYTHON_PATH=$(which python3)

cat > "$PLIST_PATH" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>${PLIST_LABEL}</string>

    <key>ProgramArguments</key>
    <array>
        <string>${PYTHON_PATH}</string>
        <string>${SCRIPT_DEST}</string>
    </array>

    <key>RunAtLoad</key>
    <true/>

    <key>KeepAlive</key>
    <true/>

    <key>StandardOutPath</key>
    <string>${HOME}/Downloads/.sorter_log.txt</string>

    <key>StandardErrorPath</key>
    <string>${HOME}/Downloads/.sorter_error.txt</string>
</dict>
</plist>
EOF

chmod 644 "$PLIST_PATH"
echo "      Plist written to: $PLIST_PATH"

# 4. Load the agent (starts immediately, also runs on every login)
echo "[4/4] Starting the sorter..."
# Unload first in case it was already loaded
launchctl unload "$PLIST_PATH" 2>/dev/null || true
launchctl load -w "$PLIST_PATH"
echo "      Sorter is now running!"

echo ""
echo "=== All done! ==="
echo ""
echo "Your Downloads folder is now being watched automatically."
echo "Every file you download will be sorted instantly."
echo ""
echo "To check what's been moved:  cat ~/Downloads/.sorter_log.txt"
echo "To stop the sorter:          launchctl unload $PLIST_PATH"
echo "To start it again:           launchctl load -w $PLIST_PATH"
echo ""
