@echo off
:: ═══════════════════════════════════════════════════════════════
::  Downloads Sorter — Windows Installer
::  Auto-installs Python if not found, then sets everything up.
::  Just double-click this file to install.
:: ═══════════════════════════════════════════════════════════════

echo.
echo  ===================================
echo   Downloads Sorter Installer
echo  ===================================
echo.

:: ── Known Python install locations (checked before PATH) ──────
set PYTHON_CMD=
set PYTHONW_CMD=

:: Check known direct paths first (bypasses PATH issues entirely)
for %%P in (
    "%LOCALAPPDATA%\Programs\Python\Python311\python.exe"
    "%LOCALAPPDATA%\Programs\Python\Python312\python.exe"
    "%LOCALAPPDATA%\Programs\Python\Python310\python.exe"
    "%LOCALAPPDATA%\Programs\Python\Python39\python.exe"
    "C:\Python311\python.exe"
    "C:\Python312\python.exe"
    "C:\Program Files\Python311\python.exe"
    "C:\Program Files\Python312\python.exe"
) do (
    if exist %%P (
        set PYTHON_CMD=%%P
        set PYTHONW_CMD=%%~dPP%%~nP\pythonw.exe
        goto :FOUND_PYTHON
    )
)

:: Try PATH commands as fallback
python --version >nul 2>&1
IF %ERRORLEVEL% EQU 0 (
    set PYTHON_CMD=python
    set PYTHONW_CMD=pythonw
    goto :FOUND_PYTHON
)

py --version >nul 2>&1
IF %ERRORLEVEL% EQU 0 (
    set PYTHON_CMD=py
    set PYTHONW_CMD=py
    goto :FOUND_PYTHON
)

:: ── Python not found anywhere — auto install ──────────────────
echo  [!] Python not found. Installing Python 3.11 automatically...
echo      This may take 2-3 minutes. A UAC prompt may appear once.
echo.

set PYTHON_URL=https://www.python.org/ftp/python/3.11.9/python-3.11.9-amd64.exe
set PYTHON_INSTALLER=%TEMP%\python_installer.exe

echo  Downloading Python 3.11...
powershell -Command "& {[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12; Invoke-WebRequest -Uri '%PYTHON_URL%' -OutFile '%PYTHON_INSTALLER%' -UseBasicParsing}"

IF NOT EXIST "%PYTHON_INSTALLER%" (
    echo.
    echo  [ERROR] Download failed. Please check your internet connection
    echo  or install Python manually from https://www.python.org/downloads/
    echo  Check "Add Python to PATH" during install, then re-run this file.
    echo.
    pause
    exit /b 1
)

echo  Installing Python 3.11...
"%PYTHON_INSTALLER%" /quiet InstallAllUsers=0 PrependPath=1 Include_pip=1 Include_launcher=1

:: Wait longer for install — silent installs can take a while
echo  Waiting for install to complete...
timeout /t 15 /nobreak >nul

:: Clean up installer
IF EXIST "%PYTHON_INSTALLER%" del "%PYTHON_INSTALLER%" >nul 2>&1

:: Point directly to the known install path — no PATH needed
set PYTHON_CMD=%LOCALAPPDATA%\Programs\Python\Python311\python.exe
set PYTHONW_CMD=%LOCALAPPDATA%\Programs\Python\Python311\pythonw.exe

:: Verify it actually exists at that path
IF NOT EXIST "%PYTHON_CMD%" (
    echo.
    echo  [ERROR] Python installed but not found at expected location.
    echo  Please restart your computer and re-run this installer.
    echo.
    pause
    exit /b 1
)

echo  [OK] Python 3.11 installed successfully.
echo.

:FOUND_PYTHON
echo  [OK] Python found: %PYTHON_CMD%
echo.

:: ── Install libraries ─────────────────────────────────────────
echo  [1/4] Installing required libraries...
"%PYTHON_CMD%" -m pip install watchdog pystray pillow win10toast --quiet --upgrade
IF %ERRORLEVEL% NEQ 0 (
    echo  [ERROR] Library install failed. Check your internet connection.
    pause
    exit /b 1
)
echo  [OK] Libraries installed.

:: ── Copy script to AppData ────────────────────────────────────
echo  [2/4] Installing sorter script...
set DEST=%APPDATA%\DownloadsSorter
mkdir "%DEST%" 2>nul
copy /Y "%~dp0windows_downloads_sorter.py" "%DEST%\downloads_sorter.py" >nul
IF %ERRORLEVEL% NEQ 0 (
    echo  [ERROR] Could not copy sorter script.
    echo  Make sure windows_downloads_sorter.py is in the same folder as this file.
    pause
    exit /b 1
)
echo  [OK] Script installed to: %DEST%

:: ── Register with Task Scheduler ─────────────────────────────
echo  [3/4] Registering to run on login...
schtasks /delete /tn "DownloadsSorter" /f >nul 2>&1

:: Verify pythonw exists (for silent background running)
IF NOT EXIST "%PYTHONW_CMD%" set PYTHONW_CMD=%PYTHON_CMD%

schtasks /create /tn "DownloadsSorter" ^
    /tr "\"%PYTHONW_CMD%\" \"%DEST%\downloads_sorter.py\"" ^
    /sc ONLOGON ^
    /rl LIMITED ^
    /f >nul

IF %ERRORLEVEL% NEQ 0 (
    echo  [WARN] Could not register with Task Scheduler.
    echo  The sorter will need to be started manually after reboot.
) ELSE (
    echo  [OK] Registered with Task Scheduler.
)

:: ── Start it now ──────────────────────────────────────────────
echo  [4/4] Starting Downloads Sorter...
start "" "%PYTHONW_CMD%" "%DEST%\downloads_sorter.py"

echo.
echo  ===================================
echo   All done!
echo  ===================================
echo.
echo   Downloads Sorter is now running.
echo   - Tray icon appears bottom-right of taskbar
echo   - Notifications pop up when files are sorted
echo   - Starts automatically on every login
echo   - Files are NEVER deleted or overwritten
echo.
echo   To uninstall:
echo     schtasks /delete /tn "DownloadsSorter" /f
echo     rmdir /s /q "%APPDATA%\DownloadsSorter"
echo.
pause
