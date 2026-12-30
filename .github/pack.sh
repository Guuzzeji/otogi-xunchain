#!/usr/bin/env bash
# The packages players and recomp launchers download, from both built launchers. Each holds
# recomplauncher.json, which RecompLauncher and Quiver read to set the game up:
#   <name>-windows-x64.zip, <name>-linux-x86_64.tar.gz, <name>-linux-x86_64.AppImage
# Launchers pick by those words (a .zip before a bare .exe, an AppImage before a tarball).
# Usage: pack.sh <otogi-xunchain.exe> <otogi-xunchain-linux-x86_64> <name> <out folder>
# Needs zip, mksquashfs and curl. RUNTIME=<file> uses that AppImage runtime instead of downloading it.
set -euo pipefail
win=$1 linux=$2 name=$3 out=$4
repo=$(cd "$(dirname "$0")/.." && pwd)
bin=otogi-xunchain-linux-x86_64
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$out"
out=$(cd "$out" && pwd)
extras=("$repo/recomplauncher.json" "$repo/setup/assets/THIRD-PARTY-NOTICES.txt" "$repo/setup/assets/OFL-ShipporiMinchoB1.txt")

mkdir "$tmp/win" "$tmp/tar"
install -m755 "$win" "$tmp/win/otogi-xunchain.exe"
install -m644 "${extras[@]}" "$tmp/win"
rm -f "$out/$name-windows-x64.zip"
(cd "$tmp/win" && zip -q9 "$out/$name-windows-x64.zip" ./*)

# A tarball keeps the exec bit, which a browser download drops.
install -m755 "$linux" "$tmp/tar/$bin"
install -m644 "${extras[@]}" "$tmp/tar"
tar -czf "$out/$name-linux-x86_64.tar.gz" --owner=0 --group=0 -C "$tmp/tar" .

# An AppImage is a runtime (it mounts the rest and starts AppRun) with a squashfs after it.
# This runtime is static: no libfuse on the player's PC.
app=$tmp/AppDir
mkdir -p "$app/usr/bin"
install -m755 "$linux" "$app/usr/bin/$bin"
install -m644 "${extras[@]}" "$app"
install -m644 "$repo/setup/assets/otogi-xunchain.png" "$app/otogi-xunchain.png"
ln -s otogi-xunchain.png "$app/.DirIcon"
ln -s "usr/bin/$bin" "$app/AppRun"
cat > "$app/otogi-xunchain.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Otogi XUnchain
Exec=$bin
Icon=otogi-xunchain
Categories=Game;
DESKTOP
runtime=${RUNTIME:-$tmp/runtime}
[ -f "$runtime" ] || curl -fsSL --retry 3 -o "$runtime" https://github.com/AppImage/type2-runtime/releases/download/20251108/runtime-x86_64
echo "2fca8b443c92510f1483a883f60061ad09b46b978b2631c807cd873a47ec260d  $runtime" | sha256sum -c --quiet
mksquashfs "$app" "$tmp/app.sqfs" -root-owned -noappend -comp zstd -quiet -no-progress
image=$out/$name-linux-x86_64.AppImage
cat "$runtime" "$tmp/app.sqfs" > "$image"
chmod 755 "$image"

# Broken packages fail here, not on a player's PC: unpack them again and look.
unzip -tq "$out/$name-windows-x64.zip"
(cd "$tmp" && "$image" --appimage-extract > /dev/null)
cmp "$tmp/squashfs-root/AppRun" "$linux"
cmp "$tmp/squashfs-root/recomplauncher.json" "$repo/recomplauncher.json"
for p in $(sed -n 's/.*"program": \[\(.*\)\].*/\1/p' "$repo/recomplauncher.json" | tr -d '",'); do
  case $p in
    *.AppImage) ;; # launchers rename this one to the downloaded file
    *) [ -e "$tmp/win/$p" ] || [ -e "$tmp/tar/$p" ] || { echo "recomplauncher.json starts $p, which no package has" >&2; exit 1; } ;;
  esac
done
ls -l "$out/$name-"*
