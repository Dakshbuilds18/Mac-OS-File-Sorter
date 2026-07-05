#!/usr/bin/env bash
# ═══════════════════════════════════════════════════════════════════
#  Downloads Sorter — Universal macOS Installer
#  Automatically sorts your Downloads folder in real time.
#
#  Usage:
#    bash setup.sh
#
#  Or via curl (after hosting on GitHub Gist):
#    curl -fsSL <your_gist_raw_url> | bash
# ═══════════════════════════════════════════════════════════════════

set -e

# ── Colors ────────────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m'

echo ""
echo -e "${BOLD}${CYAN}═══════════════════════════════════════${NC}"
echo -e "${BOLD}${CYAN}   Downloads Sorter — Installer        ${NC}"
echo -e "${BOLD}${CYAN}═══════════════════════════════════════${NC}"
echo ""

# ── Check macOS ───────────────────────────────────────────────────
if [[ "$OSTYPE" != "darwin"* ]]; then
  echo -e "${RED}✗ This script is for macOS only.${NC}"
  exit 1
fi

# ── Check Python 3.10+ (skip Xcode's broken bundled version) ─────
PYTHON=""

# Only consider non-Xcode pythons at 3.10+
for candidate in \
    /opt/homebrew/bin/python3.11 \
    /opt/homebrew/bin/python3.12 \
    /opt/homebrew/bin/python3.10 \
    /opt/homebrew/bin/python3 \
    /usr/local/bin/python3.11 \
    /usr/local/bin/python3.12 \
    /usr/local/bin/python3.10 \
    /usr/local/bin/python3 \
    /usr/bin/python3; do
  if [ -x "$candidate" ]; then
    # Skip Xcode's bundled Python
    REAL=$(readlink -f "$candidate" 2>/dev/null || echo "$candidate")
    if [[ "$REAL" == *"Xcode"* ]] || [[ "$REAL" == *"CommandLineTools"* ]]; then
      continue
    fi
    PYVER=$("$candidate" -c "import sys; print(sys.version_info.minor)" 2>/dev/null)
    PYMAJ=$("$candidate" -c "import sys; print(sys.version_info.major)" 2>/dev/null)
    if [ "$PYMAJ" -eq 3 ] && [ "$PYVER" -ge 10 ]; then
      PYTHON="$candidate"
      break
    fi
  fi
done

# No compatible Python found — install via Homebrew
if [ -z "$PYTHON" ]; then
  echo -e "${YELLOW}⚠ No compatible Python (3.10+) found. Will install via Homebrew.${NC}"

  # Check for Homebrew
  if ! command -v brew &>/dev/null; then
    echo -e "${CYAN}Installing Homebrew (you may be prompted for your Mac password)...${NC}"
    # Fix common permission issues before installing Homebrew
    sudo chown -R $(whoami) /usr/local/bin /usr/local/lib /usr/local/sbin 2>/dev/null || true
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

    # Add Homebrew to PATH for this session (Apple Silicon vs Intel)
    if [ -f /opt/homebrew/bin/brew ]; then
      eval "$(/opt/homebrew/bin/brew shellenv)"
    elif [ -f /usr/local/bin/brew ]; then
      eval "$(/usr/local/bin/brew shellenv)"
    fi
  else
    echo -e "${GREEN}✓ Homebrew already installed.${NC}"
  fi

  echo -e "${CYAN}Installing Python 3.11 via Homebrew...${NC}"
  brew install python@3.11 --quiet

  # Find the newly installed python
  for candidate in /opt/homebrew/bin/python3.11 /usr/local/bin/python3.11; do
    if [ -x "$candidate" ]; then
      PYTHON="$candidate"
      break
    fi
  done

  if [ -z "$PYTHON" ]; then
    echo -e "${RED}✗ Python 3.11 install failed. Please install manually from https://www.python.org/downloads/${NC}"
    exit 1
  fi

  echo -e "${GREEN}✓ Python 3.11 installed successfully.${NC}"
fi

echo -e "${GREEN}✓ Python found:${NC} $PYTHON ($($PYTHON --version 2>&1))"

# ── Detect paths ─────────────────────────────────────────────────
DOWNLOADS="$HOME/Downloads"
SUPPORT_DIR="$HOME/Library/Application Support/DownloadsSorter"
SCRIPT_PATH="$SUPPORT_DIR/downloads_sorter.py"
PLIST_LABEL="com.downloadssorter.agent"
PLIST_PATH="$HOME/Library/LaunchAgents/$PLIST_LABEL.plist"

echo -e "${GREEN}✓ Downloads folder:${NC} $DOWNLOADS"

# ── Scan existing folders ─────────────────────────────────────────
echo ""
echo -e "${CYAN}Scanning your existing Downloads folders...${NC}"
while IFS= read -r -d '' dir; do
  name=$(basename "$dir")
  if [[ "$name" != .* ]]; then
    echo -e "  📁 Found: $name"
  fi
done < <(find "$DOWNLOADS" -maxdepth 1 -mindepth 1 -type d -print0)
echo ""

# ── Install Python libraries ──────────────────────────────────────
echo -e "${CYAN}[1/4] Installing required Python libraries...${NC}"
"$PYTHON" -m pip install --user watchdog pystray pillow --quiet
echo -e "${GREEN}✓ Libraries installed.${NC}"

# ── Create support directory ──────────────────────────────────────
echo -e "${CYAN}[2/4] Setting up sorter script...${NC}"
mkdir -p "$SUPPORT_DIR"

# ── Write the sorter script ───────────────────────────────────────
cat > "$SCRIPT_PATH" << 'PYEOF'
#!/usr/bin/env python3
"""
Downloads Sorter — Universal macOS Edition
Auto-sorts your Downloads folder in real time.
Uses pystray for menu bar icon (works on Python 3.9+).
Uses osascript for native macOS notifications (no library needed).
"""

import shutil
import time
import logging
import subprocess
import threading
from pathlib import Path
from collections import deque
from watchdog.observers import Observer
from watchdog.events import FileSystemEventHandler
from PIL import Image, ImageDraw
import pystray

# ── Paths ─────────────────────────────────────────────────────────
DOWNLOADS = Path.home() / "Downloads"
LOG_FILE  = DOWNLOADS / ".sorter_log.txt"

# ── Logging ───────────────────────────────────────────────────────
logging.basicConfig(
    filename=str(LOG_FILE),
    level=logging.INFO,
    format="%(asctime)s  %(message)s",
    datefmt="%Y-%m-%d %H:%M:%S",
)

def log(msg):
    logging.info(msg)
    print(msg)

# ── Protected names ───────────────────────────────────────────────
PROTECTED_FILES = {
    "downloads_sorter.py", "install.sh", "setup.sh",
    ".DS_Store", ".localized", ".sorter_log.txt", ".sorter_error.txt",
}

PROTECTED_DIRS = set(
    p.name for p in DOWNLOADS.iterdir()
    if p.is_dir() and not p.name.startswith(".")
)

# ── Folder rules ──────────────────────────────────────────────────
RULES = [
    ("Installers & Apps", lambda name, ext:
        ext in {".dmg", ".pkg", ".exe", ".msi", ".appimage"}
        or name.endswith(".app")),

    ("Images", lambda name, ext:
        ext in {".jpg", ".jpeg", ".png", ".gif", ".webp", ".heic", ".heif",
                ".avif", ".svg", ".bmp", ".tiff", ".tif", ".raw", ".cr2"}),

    ("Videos", lambda name, ext:
        ext in {".mp4", ".mov", ".m4v", ".avi", ".mkv", ".wmv", ".hevc", ".webm"}),

    ("Audio", lambda name, ext:
        ext in {".mp3", ".wav", ".aiff", ".flac", ".m4a", ".ogg", ".aac"}),

    ("Documents", lambda name, ext:
        ext in {".pdf", ".doc", ".docx", ".txt", ".rtf", ".odt",
                ".pages", ".epub", ".mobi"}),

    ("Spreadsheets", lambda name, ext:
        ext in {".xls", ".xlsx", ".csv", ".numbers", ".ods"}),

    ("Presentations", lambda name, ext:
        ext in {".ppt", ".pptx", ".key", ".odp"}),

    ("Archives", lambda name, ext:
        ext in {".zip", ".rar", ".7z", ".tar", ".gz", ".bz2", ".xz"}),

    ("Code", lambda name, ext:
        ext in {".py", ".js", ".ts", ".html", ".css", ".json", ".xml",
                ".sh", ".rb", ".go", ".rs", ".cpp", ".c", ".h", ".java",
                ".swift", ".kt", ".php", ".sql", ".yaml", ".yml",
                ".toml", ".ipynb", ".r", ".md", ".bat", ".ps1"}),

    ("Fonts", lambda name, ext:
        ext in {".ttf", ".otf", ".woff", ".woff2", ".eot"}),

    ("Torrents",             lambda name, ext: ext == ".torrent"),
    ("Calendar & Contacts",  lambda name, ext: ext in {".ics", ".vcf"}),
]

def classify(filepath: Path) -> str:
    name = filepath.name
    ext  = filepath.suffix.lower()
    for folder, rule in RULES:
        if rule(name, ext):
            return folder
    return "Misc"

# ── Notifications (osascript — no library needed) ─────────────────
def notify(filename, folder):
    script = (
        f'display notification "Moved to: {folder}" '
        f'with title "Downloads Sorter" '
        f'subtitle "{filename}"'
    )
    subprocess.run(["osascript", "-e", script], capture_output=True)

# ── Recent moves ──────────────────────────────────────────────────
recent_moves = deque(maxlen=10)

# ── Safe move ─────────────────────────────────────────────────────
def safe_move(src: Path, dst: Path):
    if not src.exists():
        raise FileNotFoundError(f"Source gone: {src}")
    try:
        dst.relative_to(DOWNLOADS)
    except ValueError:
        raise PermissionError(f"Refused: destination outside Downloads: {dst}")

    final_dst = dst
    counter = 1
    while final_dst.exists():
        final_dst = dst.parent / f"{dst.stem}_{counter}{dst.suffix}"
        counter += 1

    shutil.move(str(src), str(final_dst))
    return final_dst

# ── Move logic ────────────────────────────────────────────────────
def move_item(filepath: Path):
    time.sleep(1.5)

    if not filepath.exists():
        return

    name = filepath.name

    if name in PROTECTED_FILES or name.startswith(".") or name.startswith("~$"):
        return
    if filepath.is_dir() and name in PROTECTED_DIRS:
        return
    if filepath.is_dir() and not name.endswith(".app"):
        return
    if filepath.suffix.lower() in {".crdownload", ".part", ".download", ".tmp"}:
        return

    destination_folder = classify(filepath)

    dest_dir = None
    for existing in DOWNLOADS.iterdir():
        if existing.is_dir() and existing.name.lower() == destination_folder.lower():
            dest_dir = existing
            destination_folder = existing.name
            break
    if dest_dir is None:
        dest_dir = DOWNLOADS / destination_folder

    if not dest_dir.exists():
        dest_dir.mkdir(parents=True)
        log(f"Created new folder: {destination_folder}/")
        PROTECTED_DIRS.add(destination_folder)

    try:
        final_path = safe_move(filepath, dest_dir / name)
        log(f"Moved: {name}  ->  {destination_folder}/")
        notify(name, destination_folder)
        recent_moves.appendleft((name, destination_folder))
    except Exception as e:
        log(f"ERROR moving {name}: {e}")

# ── Watchdog ──────────────────────────────────────────────────────
class DownloadsHandler(FileSystemEventHandler):
    def on_created(self, event):
        fp = Path(event.src_path)
        if fp.parent == DOWNLOADS:
            move_item(fp)

    def on_moved(self, event):
        fp = Path(event.dest_path)
        if fp.parent == DOWNLOADS:
            move_item(fp)

# ── Menu bar icon (pystray) ───────────────────────────────────────
def create_icon_image():
    img = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    draw.rectangle([8, 8, 56, 56], fill=(50, 50, 50))
    draw.text((16, 20), "DL", fill=(255, 255, 255))
    return img

def show_recent(icon, item):
    if not recent_moves:
        msg = "No files sorted yet this session."
    else:
        msg = "\n".join(f"{n}  ->  {f}/" for n, f in recent_moves)
    subprocess.run([
        "osascript", "-e",
        f'display dialog "{msg}" with title "Downloads Sorter" buttons {{"OK"}} default button "OK"'
    ], capture_output=True)

def quit_sorter(icon, item):
    icon.stop()

def run_tray():
    menu = pystray.Menu(
        pystray.MenuItem("Recent Moves", show_recent),
        pystray.Menu.SEPARATOR,
        pystray.MenuItem("Quit", quit_sorter),
    )
    icon = pystray.Icon(
        "Downloads Sorter",
        create_icon_image(),
        "Downloads Sorter",
        menu
    )
    icon.run()

# ── Watcher ───────────────────────────────────────────────────────
def start_watcher():
    log("Downloads Sorter started.")
    handler = DownloadsHandler()
    observer = Observer()
    observer.schedule(handler, str(DOWNLOADS), recursive=False)
    observer.start()
    try:
        while True:
            time.sleep(5)
    except Exception:
        observer.stop()
    observer.join()

# ── Main ──────────────────────────────────────────────────────────
if __name__ == "__main__":
    threading.Thread(target=start_watcher, daemon=True).start()
    run_tray()
PYEOF

chmod +x "$SCRIPT_PATH"
echo -e "${GREEN}✓ Sorter script installed to:${NC} $SCRIPT_PATH"

# ── Write launchd plist ───────────────────────────────────────────
echo -e "${CYAN}[3/4] Registering with macOS to run on login...${NC}"
mkdir -p "$HOME/Library/LaunchAgents"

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
        <string>${PYTHON}</string>
        <string>${SCRIPT_PATH}</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
    <key>StandardOutPath</key>
    <string>${DOWNLOADS}/.sorter_log.txt</string>
    <key>StandardErrorPath</key>
    <string>${DOWNLOADS}/.sorter_error.txt</string>
</dict>
</plist>
EOF

chmod 644 "$PLIST_PATH"
echo -e "${GREEN}✓ Launch agent registered.${NC}"

# ── Start it now ──────────────────────────────────────────────────
echo -e "${CYAN}[4/4] Starting Downloads Sorter...${NC}"
launchctl unload "$PLIST_PATH" 2>/dev/null || true
launchctl load -w "$PLIST_PATH"
echo -e "${GREEN}✓ Downloads Sorter is running!${NC}"

# ── Done ──────────────────────────────────────────────────────────
echo ""
echo -e "${BOLD}${GREEN}═══════════════════════════════════════${NC}"
echo -e "${BOLD}${GREEN}   All done! Here's what was set up:   ${NC}"
echo -e "${BOLD}${GREEN}═══════════════════════════════════════${NC}"
echo ""
echo -e "  📥  Menu bar icon shows last 10 sorted files"
echo -e "  🔔  Notifications tell you where each file went"
echo -e "  🔄  Starts automatically every time you log in"
echo -e "  🔒  Files are never deleted or overwritten"
echo ""
echo -e "${BOLD}Useful commands:${NC}"
echo -e "  View log:     cat ~/Downloads/.sorter_log.txt"
echo -e "  Stop sorter:  launchctl unload $PLIST_PATH"
echo -e "  Start again:  launchctl load -w $PLIST_PATH"
echo -e "  Uninstall:    launchctl unload $PLIST_PATH && rm -rf \"$SUPPORT_DIR\" && rm \"$PLIST_PATH\""
echo ""
