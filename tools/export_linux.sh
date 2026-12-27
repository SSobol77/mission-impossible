#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
# Export the Linux x86_64 release build and package it as build/sky-clans-linux-x86_64.tar.gz.
# Requires Godot 4.8 ($GODOT_BIN or `godot`) and installed 4.8.stable Linux export templates.
set -euo pipefail
cd "$(dirname "$0")/.."

GODOT_BIN="${GODOT_BIN:-$(command -v godot || true)}"
[ -n "$GODOT_BIN" ] || { echo "export_linux: Godot not found (set GODOT_BIN)" >&2; exit 2; }

version=$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)
out_dir=build/linux
pkg_dir=build/pkg/sky-clans-${version}-linux-x86_64
# A running game reads its data from the binary by path: replacing the file under it makes it read garbage and crash.
for exe in /proc/[0-9]*/exe; do
	target=$(readlink "$exe" 2>/dev/null) || continue
	if [ "${target% (deleted)}" = "$PWD/$out_dir/sky-clans.x86_64" ]; then
		pid=${exe#/proc/}
		echo "export_linux: the game runs from $out_dir (process ${pid%/exe}), close it first" >&2
		exit 1
	fi
done
rm -rf "$out_dir" "$pkg_dir"
mkdir -p "$out_dir" "$pkg_dir"

"$GODOT_BIN" --headless --path . --import >/dev/null
"$GODOT_BIN" --headless --path . --export-release "Linux" "$out_dir/sky-clans.x86_64"
[ -x "$out_dir/sky-clans.x86_64" ] || { echo "export_linux: export produced no binary" >&2; exit 1; }
# WebRTC extension (M9-09): Godot copies the library next to the binary and loads it from there.
webrtc_lib=libwebrtc_native.linux.template_release.x86_64.so
[ -f "$out_dir/$webrtc_lib" ] || { echo "export_linux: $webrtc_lib is not next to the binary" >&2; exit 1; }
cat addons/webrtc_native/README.md addons/webrtc_native/LICENSE.* > "$out_dir/THIRD_PARTY_LICENSES.txt"

# Smoke run of the exported binary (headless, a few frames). The release build must not carry
# the debug overlay (M1-11): it announces its removal in verbose output.
smoke_log=$("$out_dir/sky-clans.x86_64" --headless --verbose --quit-after 30 2>&1)
if ! grep -q "DebugOverlay: removed (release build)" <<<"$smoke_log"; then
	echo "export_linux: debug overlay is active in the release build" >&2
	exit 1
fi

if grep -qi "gdextension\|$webrtc_lib" <<<"$(grep -i "error" <<<"$smoke_log")"; then
	echo "export_linux: the WebRTC extension does not load" >&2
	grep -i "error" <<<"$smoke_log" >&2
	exit 1
fi

cp "$out_dir/sky-clans.x86_64" "$out_dir/$webrtc_lib" "$out_dir/THIRD_PARTY_LICENSES.txt" icon.svg LICENSE "$pkg_dir/"
# User-local installer (M8-02): install.sh / uninstall.sh + desktop entry template.
cp packaging/linux/install.sh packaging/linux/uninstall.sh packaging/linux/sky-clans.desktop "$pkg_dir/"
chmod 755 "$pkg_dir/install.sh" "$pkg_dir/uninstall.sh"
cat > "$pkg_dir/README.txt" <<TXT
Skies of Clans ${version} (Linux x86_64)
Run without installing: ./sky-clans.x86_64
Install for this user (menu entry, no root): ./install.sh
  -> ~/.local/share/sky-clans, ~/.local/share/applications, ~/.local/bin/sky-clans
Uninstall: ~/.local/share/sky-clans/uninstall.sh  (--purge also deletes saves and settings)
Requirements: Vulkan or OpenGL 3.3 capable GPU driver (Mesa or vendor driver).
(c) 2027 Glaeron LLC. All rights reserved. See LICENSE, THIRD_PARTY_LICENSES.txt and
https://glaeron.com/skies-of-clans/terms/
TXT
tar -C build/pkg -czf "build/sky-clans-linux-x86_64.tar.gz" "$(basename "$pkg_dir")"
sha256sum "build/sky-clans-linux-x86_64.tar.gz" | tee "build/sky-clans-linux-x86_64.tar.gz.sha256"
