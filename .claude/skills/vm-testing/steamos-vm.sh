#!/bin/bash
# SteamOS test VM: QEMU/KVM inside WSL2 (see SKILL.md). Run in WSL, in the background.
#   OTOGI_VM_DIR=<folder> steamos-vm.sh [run|repair] [window]
#   run      the installed system (default)
#   repair   also attach the repair image, booted first, to (re)install
#   window   show the screen in a window on the Windows desktop (WSLg), for the user's visual check
# The folder holds steamos.qcow2 (made here, 25 GB) and OVMF_VARS.fd; the repair image is
# $OTOGI_REPAIR_IMG (default <folder>/steamos-repair.img). Monitor socket /tmp/otogi-steamos.mon
# (qm.py), guest SSH on 127.0.0.1:2223. A window cannot be added to a running VM: shut it down first.
set -e
VM=${OTOGI_VM_DIR:?set OTOGI_VM_DIR to the VM folder}
REPAIR=${OTOGI_REPAIR_IMG:-$VM/steamos-repair.img}
SOCK=/tmp/otogi-steamos.mon
pgrep -f "name otogi-steamos" >/dev/null && { echo "the VM is already running" >&2; exit 1; }
mkdir -p "$VM"
[ -f "$VM/steamos.qcow2" ] || qemu-img create -f qcow2 "$VM/steamos.qcow2" 25G
[ -f "$VM/OVMF_VARS.fd" ] || cp /usr/share/OVMF/OVMF_VARS_4M.fd "$VM/OVMF_VARS.fd"
args=(
  -name otogi-steamos -enable-kvm -machine q35 -cpu host -smp 4 -m 8G
  -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd
  -drive if=pflash,format=raw,file="$VM/OVMF_VARS.fd"
  -drive file="$VM/steamos.qcow2",if=none,id=nvm,cache=unsafe -device nvme,serial=otogi,drive=nvm,bootindex=1
  -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2223-:22
  -device virtio-vga -device qemu-xhci -device usb-kbd -device usb-tablet
  -monitor unix:$SOCK,server,nowait
)
[ "${1:-run}" = repair ] && args+=(-device ahci,id=ahci -drive file="$REPAIR",format=raw,if=none,id=rep -device ide-hd,drive=rep,bus=ahci.0,bootindex=0)
if [ "$2" = window ]; then args+=(-display gtk); else args+=(-display none); fi
exec qemu-system-x86_64 "${args[@]}"
