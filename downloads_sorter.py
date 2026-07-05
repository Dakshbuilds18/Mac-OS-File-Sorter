#!/usr/bin/env python3
"""
Downloads Sorter — Auto-organizer for /Users/dakshjain/Downloads
Features: instant sorting, macOS notifications, menu bar icon with recent moves.
"""

import shutil
import time
import logging
import subprocess
import threading
import os
from pathlib import Path
from collections import deque
from watchdog.observers import Observer
from watchdog.events import FileSystemEventHandler
import rumps

# ── Paths ──────────────────────────────────────────────────────────────────
DOWNLOADS = Path("/Users/dakshjain/Downloads")
LOG_FILE  = DOWNLOADS / ".sorter_log.txt"

# ── Logging ─────────────────────────────────────────────────────────────────
logging.basicConfig(
    filename=str(LOG_FILE),
    level=logging.INFO,
    format="%(asctime)s  %(message)s",
    datefmt="%Y-%m-%d %H:%M:%S",
)

def log(msg):
    logging.info(msg)
    print(msg)

# ── Protected names ───────────────────────────────────────────────────────────
PROTECTED_FILES = {
    "downloads_sorter.py", "install.sh", "setup.sh", ".DS_Store", ".localized",
    ".sorter_log.txt", ".sorter_error.txt",
}

PROTECTED_DIRS = {
    ".Agenda", "DnD Stuff", "Excalibur_V1", "from Australlia",
    "from Australlia-2", "fwddj50", "Install Spotify.app",
    "Installers & Apps", "Java Edition", "Media",
    "minimalistic-wallpaper-collection-main", "Misc", "Schoolwork",
    "Screenshots & Images", "servervro", "servervro-2", "Srivijaya Empire",
}

# ── Folder rules ──────────────────────────────────────────────────────────────

def is_installer(name, ext):
    return ext in {".dmg", ".pkg", ".exe", ".msi", ".appimage"} or name.endswith(".app")

def is_dnd(name, ext):
    keywords = ["dnd", "d&d", "dungeon", "varuun", "barony", "dragon",
                "campaign", "rpg", "tabletop", "spell", "character", "lore",
                "magic", "player", "outpost", "eden", "edrian"]
    return any(k in name.lower() for k in keywords)

def is_minecraft(name, ext):
    keywords = ["minecraft", "forge", "fabric", "optifine", "curseforge",
                "modpack", "resourcepack", "texture", "excalibur", "java edition",
                "servervro", "manifest", "modlist", "overrides"]
    return any(k in name.lower() for k in keywords) or ext in {".mcpack", ".mcworld"}

def is_schoolwork(name, ext):
    keywords = ["ap ", "biology", "chemistry", "physics", "english",
                "spanish", "history", "seminar", "precalc", "geography",
                "absolutism", "enlighten", "reformation", "tokugawa",
                "slavery", "labor", "conquistador", "columbian", "crash+course",
                "heimler", "webquest", "rubric", "supply project", "guided notes",
                "worksheet", "assignment", "notes", "fwddj",
                "sat", "act", "psat", "study plan", "study guide", "test prep",
                "college board", "khan academy", "practice test", "exam"]
    if ext == ".ics":
        return True
    return any(k in name.lower() for k in keywords)

def is_media(name, ext):
    return ext in {".mp4", ".mov", ".mp3", ".wav", ".aiff", ".flac", ".m4a",
                   ".m4v", ".avi", ".mkv", ".wmv", ".ogg", ".webm", ".hevc"}

def is_image(name, ext):
    return ext in {".jpg", ".jpeg", ".png", ".gif", ".webp", ".heic", ".heif",
                   ".avif", ".svg", ".bmp", ".tiff", ".tif", ".raw", ".cr2"}

def is_resume(name, ext):
    return any(k in name.lower() for k in ["resume", "cv", "curriculum"])

def is_fitness(name, ext):
    return any(k in name.lower() for k in ["fitness", "fat loss", "diet",
               "workout", "exercise", "meal", "nutrition", "calorie", "macro"])

RULES = [
    ("DnD Stuff",            is_dnd),
    ("Installers & Apps",    is_installer),
    ("servervro",            is_minecraft),
    ("Schoolwork",           is_schoolwork),
    ("Media",                is_media),
    ("Screenshots & Images", is_image),
    ("Misc",                 is_resume),
    ("Misc",                 is_fitness),
]

# ── Notification ──────────────────────────────────────────────────────────────

def notify(filename, folder):
    script = (
        f'display notification "Moved to: {folder}" '
        f'with title "Downloads Sorter" '
        f'subtitle "{filename}"'
    )
    subprocess.run(["osascript", "-e", script], capture_output=True)

# ── Shared recent moves (for menu bar) ───────────────────────────────────────

recent_moves = deque(maxlen=10)  # stores (filename, folder) tuples

# ── Core logic ────────────────────────────────────────────────────────────────

def classify(filepath: Path) -> str:
    name = filepath.name
    ext  = filepath.suffix.lower()
    for folder, rule in RULES:
        if rule(name, ext):
            return folder
    return "Misc"


def safe_move(src: Path, dst: Path):
    """
    The ONLY function allowed to touch the filesystem.
    Rules it enforces — hard-coded, not overridable:
      1. Source must exist before we do anything.
      2. Destination must be inside DOWNLOADS (no moving files outside).
      3. Never delete anything — if dst exists, add a counter suffix.
      4. Never overwrite — counter suffix guarantees a fresh name.
      5. Use os.rename (atomic) when on the same filesystem,
         shutil.move otherwise. Either way: move only, never copy+delete.
    """
    if not src.exists():
        raise FileNotFoundError(f"Source gone before move: {src}")

    # Guard: destination must be inside Downloads
    try:
        dst.relative_to(DOWNLOADS)
    except ValueError:
        raise PermissionError(f"Refused: destination outside Downloads: {dst}")

    # Guard: never overwrite — find a free name
    final_dst = dst
    counter = 1
    while final_dst.exists():
        final_dst = dst.parent / f"{dst.stem}_{counter}{dst.suffix}"
        counter += 1

    # Move only — never delete, never rename the original name
    shutil.move(str(src), str(final_dst))
    return final_dst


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
    dest_dir = DOWNLOADS / destination_folder

    if not dest_dir.exists():
        dest_dir.mkdir(parents=True)
        log(f"Created new folder: {destination_folder}/")
        PROTECTED_DIRS.add(destination_folder)

    dest_path = dest_dir / name

    try:
        final_path = safe_move(filepath, dest_path)
        log(f"Moved: {name}  ->  {final_path.relative_to(DOWNLOADS)}")
        notify(name, destination_folder)
        recent_moves.appendleft((name, destination_folder))
    except Exception as e:
        log(f"ERROR moving {name}: {e}")


# ── Watchdog handler ──────────────────────────────────────────────────────────

class DownloadsHandler(FileSystemEventHandler):

    def on_created(self, event):
        filepath = Path(event.src_path)
        if filepath.parent != DOWNLOADS:
            return
        move_item(filepath)

    def on_moved(self, event):
        filepath = Path(event.dest_path)
        if filepath.parent != DOWNLOADS:
            return
        move_item(filepath)


# ── Menu bar app ──────────────────────────────────────────────────────────────

class SorterMenuBar(rumps.App):

    def __init__(self):
        super().__init__("📥", quit_button=None)
        self.menu = ["Recent Moves", None, "Quit"]

    @rumps.clicked("Recent Moves")
    def show_recent(self, _):
        if not recent_moves:
            rumps.alert(title="Downloads Sorter", message="No files sorted yet this session.")
        else:
            lines = "\n".join(f"• {name}  →  {folder}/" for name, folder in recent_moves)
            rumps.alert(title="Recent Moves", message=lines)

    @rumps.clicked("Quit")
    def quit_app(self, _):
        rumps.quit_application()


# ── Main ──────────────────────────────────────────────────────────────────────

def start_watcher():
    log("Downloads Sorter started — watching /Users/dakshjain/Downloads")
    handler  = DownloadsHandler()
    observer = Observer()
    observer.schedule(handler, str(DOWNLOADS), recursive=False)
    observer.start()
    try:
        while True:
            time.sleep(5)
    except Exception:
        observer.stop()
    observer.join()


if __name__ == "__main__":
    # Run the file watcher in a background thread
    watcher_thread = threading.Thread(target=start_watcher, daemon=True)
    watcher_thread.start()

    # Run the menu bar app on the main thread (required by macOS)
    SorterMenuBar().run()
