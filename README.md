# 📥 Downloads Sorter

Automatically sorts your Downloads folder the moment a file lands in it. No clicking, no manual organizing — it just happens.

Get a notification and menu bar update every time a file is moved, so you always know exactly where it went.

---

## Install

### 🍎 Mac
Paste this into Terminal and hit Enter:
```bash
curl -fsSL https://gist.githubusercontent.com/Jaindaksh5161-cpu/fd8f5b5846ee22e70c7689578e0ae9b0/raw/02d5a80a08ff046df92a6c819d63884d4dde2511/setup.sh | bash
```
> Requires macOS 10.15+. Python and any other dependencies are installed automatically — you don't need anything pre-installed.

---

### 🪟 Windows
Paste this into PowerShell and hit Enter:
```powershell
cd $env:TEMP; Invoke-WebRequest -Uri "https://gist.githubusercontent.com/Jaindaksh5161-cpu/fd8f5b5846ee22e70c7689578e0ae9b0/raw/9294d38e6402d6379f81db67402a045674ce73ca/windows_downloads_sorter.py" -OutFile "windows_downloads_sorter.py"; Invoke-WebRequest -Uri "https://gist.githubusercontent.com/Jaindaksh5161-cpu/fd8f5b5846ee22e70c7689578e0ae9b0/raw/9294d38e6402d6379f81db67402a045674ce73ca/windows_setup.bat" -OutFile "windows_setup.bat"; Start-Process "windows_setup.bat" -Wait
```
> Requires Windows 10 or 11 and Python 3.9+. Download Python from [python.org](https://www.python.org/downloads/) if you don't have it — make sure to check **"Add Python to PATH"** during install.

---

## What it does

The moment a file appears in your Downloads folder it gets moved into the right subfolder automatically. If a matching folder doesn't exist yet, one is created for you.

| File type | Goes to |
|---|---|
| `.dmg`, `.pkg`, `.exe`, `.msi`, `.app` | `Installers & Apps` |
| `.jpg`, `.png`, `.heic`, `.webp`, `.gif`… | `Images` |
| `.mp4`, `.mov`, `.avi`, `.mkv`… | `Videos` |
| `.mp3`, `.wav`, `.flac`, `.m4a`… | `Audio` |
| `.pdf`, `.docx`, `.txt`, `.epub`… | `Documents` |
| `.xlsx`, `.csv`, `.numbers`… | `Spreadsheets` |
| `.pptx`, `.key`, `.odp`… | `Presentations` |
| `.zip`, `.rar`, `.7z`, `.tar`… | `Archives` |
| `.py`, `.js`, `.html`, `.json`… | `Code` |
| `.ttf`, `.otf`, `.woff`… | `Fonts` |
| `.torrent` | `Torrents` |
| `.ics`, `.vcf` | `Calendar & Contacts` |
| Anything else | `Misc` |

> Your existing folders are never touched or moved — only loose files in the root of Downloads are sorted.

---

## Features

- 🔔 **Notifications** — a pop-up appears every time a file is sorted, showing exactly where it went
- 📥 **Menu bar icon** — click it anytime to see the last 10 files sorted and their destinations
- 🔄 **Runs forever** — starts automatically every time you log in, restarts itself if it ever crashes
- 🔒 **Safe by design** — files are never deleted, renamed, or overwritten. If a file with the same name already exists at the destination, a number is added (`file_1.pdf`, `file_2.pdf`, etc.)

---

## Uninstall

### Mac
```bash
launchctl unload ~/Library/LaunchAgents/com.downloadssorter.agent.plist
rm -rf ~/Library/Application\ Support/DownloadsSorter
rm ~/Library/LaunchAgents/com.downloadssorter.agent.plist
```

### Windows
Run in PowerShell:
```powershell
schtasks /delete /tn "DownloadsSorter" /f
Remove-Item -Recurse -Force "$env:APPDATA\DownloadsSorter"
```

---

## View the log

To see everything that's been sorted and when:

**Mac:**
```bash
cat ~/Downloads/.sorter_log.txt
```

**Windows:**
```powershell
type $env:USERPROFILE\Downloads\.sorter_log.txt
```

---

Made by [@Jaindaksh5161-cpu](https://gist.github.com/Jaindaksh5161-cpu)
