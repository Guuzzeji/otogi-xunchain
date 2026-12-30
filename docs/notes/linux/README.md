# Linux port notes

Notes on the Linux port: the build, the host layer, the renderer on Mesa and WSLg, the Win32 compat fixes, the
launcher on SDL, release builds and the SteamOS problems.

- [build-and-host.md](build-and-host.md): how `zig build` picks the Linux target and toolkit files, and what `host.zig` covers.
- [renderer-and-wslg.md](renderer-and-wslg.md): the GL ES context through EGL on Mesa, and the WSLg llvmpipe vs D3D12 speed.
- [vulkan-on-linux.md](vulkan-on-linux.md): `gfx = vulkan` on Linux (Mesa's Zink, with the fallback to OpenGL ES), and the backend label and setting row fix.
- [mmio-traps.md](mmio-traps.md): the AC'97 MMIO trap on x86-64 Linux (`mmio_ctx_t`, the SIGSEGV handler).
- [handles.md](handles.md): guest handles crashing the Win32 compat layer, and the `obj_of` arena check.
- [file-name-case.md](file-name-case.md): the disc's file-name case vs the title's, and `fold_case`.
- [menus-and-fonts.md](menus-and-fonts.md): RmlUi menus on Linux, the missing Segoe/Consolas fonts, fontconfig.
- [guest-memory.md](guest-memory.md): offset-based guest memory and `RECOMP_EXT_VMA`.
- [launcher-on-sdl.md](launcher-on-sdl.md): the launcher's SDL3 window and the per-OS pieces in `setup/main.zig`.
- [launcher-frame-rate.md](launcher-frame-rate.md): the 60 fps cap and the CPU cost on llvmpipe.
- [launcher-look-png.md](launcher-look-png.md): PNG art on Linux, the PNG decoder, icons.
- [release-builds.md](release-builds.md): the Linux launcher built in `debian:trixie`, and the release git bundle.
- [cpu-baseline-sigill.md](cpu-baseline-sigill.md): the 0.13.0 SIGILL on the Steam Deck and the baseline CPU target.
- [environ-segfault.md](environ-segfault.md): the 0.13.1 segfault after `unsetenv`, and `host.ownEnviron`.
- [headers-on-steamos.md](headers-on-steamos.md): building on SteamOS with no dev headers.
- [tarball-exec-bit.md](tarball-exec-bit.md): why the Linux launcher ships as a `.tar.gz` too.
