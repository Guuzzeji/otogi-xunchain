# Launcher notes

Notes on otogi-xunchain.exe (the launcher, formerly setup): build pipeline, disc dumps, downloads, UI host and RmlUi, controller layout, pages, settings, saves, self-update and logs.

- [launcher-overview.md](launcher-overview.md): what the launcher is and how it grew out of setup.
- [build-pipeline.md](build-pipeline.md): the build steps, stamps, tool output, zig cache and the first measured run.
- [build-time-estimate-and-stop.md](build-time-estimate-and-stop.md): the per-step time estimate and the Stop button (job object).
- [disc-dumps.md](disc-dumps.md): accepted sources (redump, XISO, folder) and the default.xbe check.
- [downloads.md](downloads.md): fetch before translating, three tries, resume by stamp.
- [ui-host-and-rmlui.md](ui-host-and-rmlui.md): the window, the RmlUi build and the Zig-to-page bridge.
- [rcss-gotchas.md](rcss-gotchas.md): RmlUi/RCSS things that did not work and the workarounds.
- [launcher-look-and-art.md](launcher-look-and-art.md): game art, gold on ink, fonts.
- [pad-controls-and-layout.md](pad-controls-and-layout.md): pad navigation, right-stick scrolling and the pad-first two-level layout.
- [install-page.md](install-page.md): Install tabs, build state, Stop, Uninstall.
- [linux-icons.md](linux-icons.md): MDL2 icons swapped for Unicode symbols on Linux.
- [app-icons.md](app-icons.md): make-icons.ps1 and the embedded .ico files.
- [steamos-game-mode.md](steamos-game-mode.md): Game Mode console layout and the Steam keyboard.
- [settings-page.md](settings-page.md): settings.ini editing and the fullscreen resolution list.
- [saves-page.md](saves-page.md): UDATA save folders and SaveMeta.xbx.
- [recomp-launchers.md](recomp-launchers.md): RecompLauncher, Quiver and recomp.board: recomplauncher.json, `--prepare`, `--play`, the AppImage.
- [self-update-and-versions.md](self-update-and-versions.md): self-update, --rebuild and the version list.
- [help-and-logs.md](help-and-logs.md): log viewer, bug reports, discussions.
- [testing-by-script.md](testing-by-script.md): capturing and clicking the launcher by script, and pressing pad buttons by script.
