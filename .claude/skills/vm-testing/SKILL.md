---
name: vm-testing
description: Test a change on both Windows and Linux before it ships - WSL2 (Ubuntu) for Linux runs, a SteamOS VM in QEMU/KVM inside WSL2 for Steam Deck checks (scripted, then opened in a window for the user's own visual check), and how to reproduce, build and symbolize Linux launcher/game problems. Use for any change to the launcher, game, build or release, and for any Linux or Steam Deck bug report.
---

# Testing on Windows and Linux

**Every change is tested on both Windows and Linux before its PR.** Not "it compiles": the launcher starts
and the changed path runs. Say in the PR what was run where.

| Where | What it proves | Cost |
|---|---|---|
| Windows host | `zig build setup`, `zig build test`, `zig build` (game; needs the lifted C) | minutes |
| WSL2 (Ubuntu) | the Linux test bed: launcher builds and runs; most Linux bugs | minutes |
| SteamOS VM (QEMU/KVM in WSL2) | the Deck's own OS, KDE desktop mode, its libraries | install once |

The VM has no Vulkan, so the Deck's Game Mode (gamescope) cannot run in it: test in desktop mode.
"Boots and runs" is the bar in a VM, not frame rate.

## Where SteamOS can run: QEMU/KVM inside WSL2

- **Not VirtualBox (or VMware):** WSL2 keeps Hyper-V on, so they cannot get VT-x and run guests through
  Hyper-V's API ("NEM" in `VBox.log`): broken guest clocks, installs that never write to disk, frozen
  screens, guests that stop reading the keyboard.
- **Not Hyper-V:** a Generation 2 VM's disk, network and keyboard exist only on VMBus, and SteamOS's
  kernel has no VMBus drivers: it boots, prints "PCI: System does not support PCI", cannot find its
  disk and drops to the initramfs shell. Generation 1 is BIOS only; SteamOS needs UEFI.
- **QEMU with KVM inside WSL2 works:** WSL2 has nested virtualization (`/dev/kvm`), and QEMU gives the
  guest plain PC hardware (NVMe, AHCI, USB keyboard, virtio GPU and network). Needs, once, from the user
  (sudo password): `sudo apt install -y qemu-system-x86 ovmf && sudo usermod -aG kvm $USER`, then a new
  WSL shell. No UAC prompts after that: screenshots and keys go through QEMU's monitor socket.

Ask the user where VM files go (a spare drive) and never write host-specific paths into the repo.

## WSL2 (quick Linux)

- Zig lives in the distro's home (not on PATH); scripts go in files with LF endings, run with
  `wsl.exe -e bash <script>` from the PowerShell tool (inline `bash -c` loses quotes and `\r`).
- GPU: `GALLIUM_DRIVER=d3d12 MESA_D3D12_DEFAULT_ADAPTER_NAME=<GPU name part>`, else llvmpipe.
- The launcher builds from the command line without clicks: `otogi-xunchain <iso> <install folder>`.
  Touch `build/.stamps/<step>` files in the install folder to skip to a later step.
- WSLg's compositor (Weston) lacks protocols KDE/GNOME have (e.g. `xdg_activation_v1`), so some desktop
  behaviour never happens there. Fake it with an `LD_PRELOAD` shim around the SDL call. Example: SDL3
  unsets `XDG_ACTIVATION_TOKEN` in `Wayland_ShowWindow` under KWin (issue #49):

  ```c
  #define _GNU_SOURCE
  #include <dlfcn.h>
  #include <stdlib.h>
  void *SDL_CreateWindow(const char *t, int w, int h, unsigned long long f) {
      void *(*real)(const char *, int, int, unsigned long long) = dlsym(RTLD_NEXT, "SDL_CreateWindow");
      void *win = real(t, w, h, f);
      unsetenv("XDG_ACTIVATION_TOKEN");
      return win;
  }
  ```
  `zig cc -shared -fPIC -o /tmp/shim.so shim.c -ldl`, then run with
  `LD_PRELOAD=/tmp/shim.so XDG_ACTIVATION_TOKEN=x SDL_VIDEO_DRIVER=wayland`.

## A Linux launcher for VMs (built like the release)

The release is built in `debian:trixie`: glibc 2.41 floor, baseline x86-64. A plain WSL build links the
distro's newer glibc and will not start on SteamOS. Build for the floor; a narrow search prefix keeps
the system's SDL3/GL ES visible without putting all of `/usr/include` ahead of libc++:

```sh
mkdir -p ~/pfx/lib ~/pfx/include
for d in SDL3 EGL GLES2 GLES3 KHR; do ln -sfn /usr/include/$d ~/pfx/include/$d; done
for l in libSDL3.so libGLESv2.so; do ln -sfn /usr/lib/x86_64-linux-gnu/$l ~/pfx/lib/$l; done
zig build setup -Dtarget=x86_64-linux-gnu.2.41 -Dcpu=baseline --search-prefix ~/pfx
objdump -T zig-out/bin/otogi-xunchain | grep -oE 'GLIBC_[0-9.]+' | sort -Vu | tail -1   # <= 2.41
objdump -d zig-out/bin/otogi-xunchain | grep -m1 -E '%[yz]mm' && echo "AVX: not shippable"
```

The launcher embeds `git archive HEAD` as the game's source: commit the change first (in a scratch
clone, not the user's branch, if it is not ready), with LF line endings, or the VM builds the old game.

## Symbolizing a crash from a stripped release

Release launchers are stripped and have no build-id, so a stack (systemd-coredump, Steam's report)
gives only `binary + 0xOFFSET`. The base is `0x1000000` (non-PIE). Rebuild the same tag with
`.strip = false` on the launcher module, then for each address take 16-byte windows around it from the
release `.text`, find each window once in the rebuilt `.text`, vote on the shifted address, and
`addr2line -f -C -i` it (subtract 1 for return addresses). Zig code matches byte for byte even when
SDL headers or glibc differ; C++ from the system headers may not.

## SteamOS VM (QEMU/KVM in WSL2)

Verified with SteamOS 3.8.14: install, launcher and game all run in KDE desktop mode (software GL).

1. Newest `steamdeck-*repair*.img.bz2` from `https://steamdeck-images.steamos.cloud/recovery/`,
   decompressed (7-Zip on Windows; WSL may lack bzip2). QEMU reads the raw image as is (`format=raw`).
2. Start it with [`steamos-vm.sh`](steamos-vm.sh) in WSL, in the background (PowerShell tool,
   `run_in_background`): `OTOGI_VM_DIR=<VM folder> OTOGI_REPAIR_IMG=<image> steamos-vm.sh repair` to
   install, `steamos-vm.sh run` after. It makes the 25 GB disk on NVMe (the re-image script expects
   `/dev/nvme0n1`), boots OVMF with KVM, 4 CPUs and 8 GB, forwards SSH to `127.0.0.1:2223` and is
   headless unless given `window`. Keep the folder and image paths out of the repo (memory is fine).
3. Drive it with [`qm.py`](qm.py) on the monitor socket `/tmp/otogi-steamos.mon` (run it with WSL's
   `python3 -I`):
   - `qm.py <sock> shot <file>.png` for the screen (QEMU's `screendump`).
   - `qm.py <sock> line <text>` / `keys <name>...` to type; `hmp sendkey ret 600` holds a key. The game
     misses short taps under software GL: hold 500+ ms.
   - `mouse_move` is relative (it goes to the PS/2 mouse, through KWin's acceleration), so clicks miss.
     For exact clicks add `-qmp unix:<sock2>,server,nowait` and send QMP `input-send-event` with `abs`
     axes (0..32767). A click anywhere in a fullscreen window is enough to focus it.
   - Most work goes over SSH instead: `ssh -p 2223 deck@127.0.0.1`. Pipe scripts to `bash -s`.
4. The repair image boots to a KDE desktop. `Ctrl+Alt+F3`, log in as `deck` (no password; sudo works
   there without one), add an SSH key, `sudo systemctl start sshd`.
5. Re-image with `~/tools/repair_device.sh all` (about 2 minutes; the VM reboots when done):
   - `NOPROMPT=1` skips its zenity dialogs.
   - A VM disk has no NVMe secure format: run a copy with the `sanitize_all` line replaced by `true`,
     kept in `~/tools` (it finds files relative to itself).
   - Run it with `sudo systemd-run --unit=reimage --setenv=NOPROMPT=1 -p StandardOutput=file:/run/reimage.log ...`:
     logind kills an SSH session's processes when it closes, which cut a `nohup` run off mid-`dd`.
6. The installed system boots to Game Mode, which shows only the firmware logo without Vulkan, and
   has SSH off. Set it up offline: boot the repair image again (installed disk attached) and, for both
   partition sets (`for p in A B`; it boots B first),
   `sudo steamos-chroot --disk /dev/nvme0n1 --partset $p -- bash -c '...'` to run
   `systemctl enable sshd` and write `/etc/sddm.conf.d/zz-desktop.conf` with
   `[Autologin]` / `Session=plasma.desktop`. Mount the `home` partition (`nvme0n1p8`) and put the key in
   `deck/.ssh/authorized_keys` (owner 1000, mode 600). Shut down, start without the repair image: it
   logs in to KDE on Wayland (`wayland-0`), as a Deck in desktop mode.
7. sudo on the install needs a password: run `passwd` (in a terminal or `ssh -tt`) first.
8. The build needs the SDL3, EGL and GL ES headers, which SteamOS strips. Players do this too (the
   launcher says `MissingLibraries` without them):
   `sudo steamos-readonly disable`, `sudo pacman-key --init`,
   `sudo pacman-key --populate archlinux holo`, `sudo pacman -S sdl3 libglvnd` (reinstalling puts the
   headers back).
9. Run the launcher or game as the desktop would: a `systemd-run --user` unit (survives SSH) with
   `--setenv=WAYLAND_DISPLAY=wayland-0 --setenv=XDG_ACTIVATION_TOKEN=from-kde`, arguments
   `<disc image> <install folder>` for the launcher, working directory the install folder for the game.
   The token is what KDE sets on launch and what crashed issue #49. A full install takes about
   9 minutes with 8 GB RAM.

## Visual check by the user (SteamOS VM)

After the scripted checks pass, open the VM for the user to look at and use themselves:

1. A window cannot be added to a running headless VM. Shut the guest down cleanly (over SSH:
   `echo <password> | sudo -S systemctl poweroff`, as a script file piped to `bash -s`) and wait until
   no `otogi-steamos` QEMU process is left. Never kill QEMU while the guest runs: it is a power cut.
2. Start it with a window, in the background: `steamos-vm.sh run window`. It appears on the Windows
   desktop as "QEMU (otogi-steamos)" and logs in to KDE in about a minute. Take a `qm.py shot` to
   confirm the desktop is up.
3. Put shortcuts on the VM's desktop so the user can start each program with a double-click:
   `~/Desktop/<name>.desktop` files (`Type=Application`, `Exec=<install>/otogi-xunchain-linux-x86_64`
   or `<install>/otogi`, `Path=<install>`, `chmod +x`).
4. Tell the user what to try and how to stop:
   - Double-click the launcher and the game. KDE may ask once whether to run the file.
   - The mouse goes straight in (USB tablet); Ctrl+Alt+G releases a keyboard grab. In the game Enter
     is Start; click the game window first so it has focus. Software GL: slow is expected.
   - The sudo password, if one was set.
   - Shut down from inside (bottom-left menu > Shut Down, or `sudo poweroff`). Closing the QEMU window
     cuts the power.
5. QEMU exiting with code 0 while the user has the window means they closed it or shut down: ask
   before starting it again.

## Checklist for a change

- [ ] Windows: `zig build setup`, `zig build test`; `zig build` if the game changed; run what changed.
- [ ] Linux (WSL2 at least): `zig build setup`, `zig build test`; run the launcher through the changed path.
- [ ] Steam Deck/SteamOS-specific change or bug report: also the SteamOS VM, then open it in a window
      for the user's own visual check.
- [ ] PR "What was tested" names each platform and how.
