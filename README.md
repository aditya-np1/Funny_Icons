# Funny_Icons
How to assign custom icon to folder automatically!
# PureIconManagement

A lightweight Windows automation utility that replaces default yellow project folders with custom developer-themed `.ico` icons automatically.

## How It Works
- Watches your target project directory for newly created folders.
- Picks the next validated `.ico` file from your `icons/` library using a round-robin tracker (`icon_index.txt`).
- Generates a hidden `desktop.ini` file with `[.ShellClassInfo]` pointing to the chosen icon.
- Applies the required system/hidden attributes and calls Win32 `SHChangeNotify` so Windows Explorer refreshes the icon immediately.
- Runs silently in the background via a lightweight VBScript/batch launcher—no popup console windows.

## Key Files
- `script4Ico.ps1` — Core PowerShell automation script.
- `icons/` — Folder holding your curated `.ico` files.
- `icon_index.txt` — Tracks the last assigned icon index so new folders rotate cleanly.

## Quick Setup
1. Place your `.ico` files inside the `icons/` folder.
2. Update the target directory path inside `script4Ico.ps1` (for example, your `Working_project` folder).
3. Run the launcher script—or add its shortcut to Windows Startup (`shell:startup`) to keep it running silently in the background.

## Requirements
- Windows 10 / 11
- PowerShell (built-in)
