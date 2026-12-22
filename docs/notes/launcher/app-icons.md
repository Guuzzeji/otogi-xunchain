# App icons: make-icons.ps1 and the embedded .ico files

Area: launcher · Status: reference · Issues: none
Stages: none · Updated: 2026-12-21

## Summary
A PowerShell script draws the two .ico files; the launcher and the game embed them as icon 1.

## Where
- `setup/assets/make-icons.ps1`: draws both `.ico` files.
- `setup/assets/otogi-xunchain.ico`: the launcher icon.
- `setup/launcher.rc`, `src/otogi.rc`: embed the icons (`addWin32ResourceFile`).
- `setup/window.cpp`: the launcher's window class loads icon 1.

## Fix
Commit `5b09627` (Fill the Install log to the column's height; add launcher and game icons):
```powershell
# Draws the two app icons (Windows' System.Drawing, nothing to install):
Add-Type -AssemblyName System.Drawing
$bmp = New-Object System.Drawing.Bitmap $size, $size, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
```

## Details
Icons: `setup/assets/make-icons.ps1` draws both `.ico` files; `setup/launcher.rc` and `src/otogi.rc` embed them as
icon 1 (`addWin32ResourceFile`, Zig's own resource compiler). The launcher's window class loads icon 1 (`window.cpp`);
SDL3 gives the game's window the exe's first icon by itself.
