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

1. **Clone or Download the Repo**
   Download this repository as a ZIP (and extract it) or clone it to a permanent location on your PC—for example:
   `C:\PureIconManagement\`

2. **Add Your Custom Icons**
   Drop your `.ico` files into the `icons/` folder.
   > **Note:** Windows requires `.ico` format for folder icons (standard `.png` or `.jpg` files will not work).

3. **Initialize the Index Tracker**
   Make sure `icon_index.txt` is in the main folder and contains `0` on the first line so the script knows where to start assigning icons.

4. **Update Your Paths in `script4Ico.ps1`**
   Open `script4Ico.ps1` in any editor (like VS Code or Notepad) and replace the example paths with your own:
   - **Target folder:** The directory you want to watch (e.g., `C:\Users\YourName\Working_project`).
   - **Icons folder:** The path to your `icons/` directory.
   - **Index file:** The path to your `icon_index.txt` file.

5. **Run a Quick Test**
   Open PowerShell inside your `PureIconManagement` folder and run:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\script4Ico.ps1

## Requirements
- Windows 10 / 11
- PowerShell (built-in)
