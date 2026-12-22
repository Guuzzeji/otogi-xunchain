# Testing the launcher by script without stealing focus

Area: launcher · Status: reference · Issues: none
Stages: none · Updated: 2026-12-21

## Summary
PrintWindow captures the launcher even when another window covers it, and clicks are posted as mouse messages so the real cursor is not moved.

## Where
- `setup/window.cpp`: the window the captures and posted messages target.
- Related: the `vm-testing` skill (`.claude/skills/vm-testing`) for the VM side.

## Details
Testing by script without stealing focus: `PrintWindow(hwnd, dc, PW_CLIENTONLY | PW_RENDERFULLCONTENT)` captures
the window even when covered; clicks are posted `WM_MOUSEMOVE` + `WM_LBUTTONDOWN` + `WM_LBUTTONUP` in one go (with a
pause between, RmlUi's `TrackMouseEvent` sees the real cursor outside and drops the hover).
