# SteamOS Game Mode: console layout and the Steam keyboard

Area: launcher · Status: reference · Issues: none
Stages: none · Updated: 2026-12-21

## Summary
Under Game Mode (or OTOGI_CONSOLE=1) the launcher drops its title bar, goes fullscreen and scales dp to the screen height; A on a text field opens Steam's on-screen keyboard.

## Where
- `setup/window.cpp`, `setup/window_sdl.cpp`: `OTOGI_CONSOLE`, fullscreen window, dp scaling.
- `setup/window_sdl.cpp`: the `steam://open/keyboard` call on A over a text field.
- `setup/ui/theme.rcss`: the `console` class styles.

## Fix
Commit `0f29892` (Redo the launcher for controllers in the game's gold; add Quit):
```zig
    if ((down & A) && f) {
        // A text field: Steam's on-screen keyboard, in Game Mode (there is no other).
        if (console && f->GetTagName() == "input") SDL_OpenURL("steam://open/keyboard");
        f->Click();
    }
```

## Details
SteamOS Game Mode (`SteamGamepadUI=1` or `XDG_CURRENT_DESKTOP=gamescope`; `OTOGI_CONSOLE=1` forces it, Windows
too for a look): the body gets class `console` (no title bar), the SDL window goes fullscreen and dp = height /
800, so a Deck is 1 dp a pixel and a 4K TV is 2.7. A on a text field opens `steam://open/keyboard` (untested: the
VM has no Game Mode).
