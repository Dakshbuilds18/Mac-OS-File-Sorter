#!/usr/bin/env python3
"""
Downloads Sorter — Windows Edition
Auto-sorts your Downloads folder in real time.
System tray icon + notifications show you where every file went.
"""

import shutil
import time
import logging
import threading
from pathlib import Path
from collections import deque
from watchdog.observers import Observer
from watchdog.events import FileSystemEventHandler
from PIL import Image, ImageDraw
import pystray
from win10toast import ToastNotifier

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
    "downloads_sorter.py", "setup.bat", ".sorter_log.txt", ".sorter_error.txt",
}

PROTECTED_DIRS = set(
    p.name for p in DOWNLOADS.iterdir()
    if p.is_dir() and not p.name.startswith(".")
)

# ── Folder rules ──────────────────────────────────────────────────
RULES = [
    ("Installers & Apps", lambda name, ext:
        ext in {".exe", ".msi", ".msix", ".appx", ".dmg", ".pkg"}),

    ("Images", lambda name, ext:
        ext in {".jpg", ".jpeg", ".png", ".gif", ".webp", ".heic",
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

    ("Torrents",          lambda name, ext: ext == ".torrent"),
    ("Calendar & Contacts", lambda name, ext: ext in {".ics", ".vcf"}),
]

def classify(filepath: Path) -> str:
    name = filepath.name
    ext  = filepath.suffix.lower()
    for folder, rule in RULES:
        if rule(name, ext):
            return folder
    return "Misc"

# ── Notifications ─────────────────────────────────────────────────
toaster = ToastNotifier()

def notify(filename, folder):
    try:
        toaster.show_toast(
            "Downloads Sorter",
            f"{filename}  →  {folder}/",
            duration=4,
            threaded=True,
        )
    except Exception:
        pass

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

    if name in PROTECTED_FILES or name.startswith("."):
        return
    if filepath.is_dir() and name in PROTECTED_DIRS:
        return
    if filepath.is_dir():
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

# ── Tray icon ─────────────────────────────────────────────────────
def create_icon_image():
    img = Image.new("RGB", (64, 64), color=(30, 30, 30))
    draw = ImageDraw.Draw(img)
    draw.text((10, 20), "DL", fill=(255, 255, 255))
    return img

def show_recent(icon, item):
    if not recent_moves:
        icon.notify("No files sorted yet this session.", "Downloads Sorter")
    else:
        lines = "\n".join(f"{n}  ->  {f}/" for n, f in recent_moves)
        icon.notify(lines, "Recent Moves")

def quit_sorter(icon, item):
    icon.stop()

def run_tray():
    menu = pystray.Menu(
        pystray.MenuItem("Recent Moves", show_recent),
        pystray.Menu.SEPARATOR,
        pystray.MenuItem("Quit", quit_sorter),
    )
    icon = pystray.Icon("Downloads Sorter", create_icon_image(), "Downloads Sorter", menu)
    icon.run()

# ── Main ──────────────────────────────────────────────────────────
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

if __name__ == "__main__":
    threading.Thread(target=start_watcher, daemon=True).start()
    run_tray()
