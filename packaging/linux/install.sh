#!/bin/sh
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
# Skies of Clans portable Linux build: user-local installer (M8-02, docs/08-build-release.md §4).
# Installs into the user's home only (no root, no system files):
#   $XDG_DATA_HOME/sky-clans/                     game binary and WebRTC library, icon, licences, uninstall.sh, manifest
#   $XDG_DATA_HOME/applications/<APP_ID>.desktop  desktop entry (menu / launcher)
#   $XDG_DATA_HOME/icons/hicolor/scalable/apps/<APP_ID>.svg
#   ~/.local/bin/sky-clans                        launcher symlink (only if that name is free)
# XDG_DATA_HOME defaults to ~/.local/share. Every path written is listed in
# $XDG_DATA_HOME/sky-clans/installed-files.txt, which uninstall.sh reads, so uninstalling removes
# exactly what this script installed. Running it again upgrades in place.
# Usage: ./install.sh            (from the unpacked tar.gz directory)
set -eu

APP_ID="io.github.ssobol77.SkyClans"
webrtc_lib="libwebrtc_native.linux.template_release.x86_64.so"
here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
data_home=${XDG_DATA_HOME:-"$HOME/.local/share"}
prefix="$data_home/sky-clans"
apps="$data_home/applications"
icons="$data_home/icons/hicolor/scalable/apps"
bin_dir="$HOME/.local/bin"
manifest="$prefix/installed-files.txt"

for f in sky-clans.x86_64 "$webrtc_lib" icon.svg LICENSE THIRD_PARTY_LICENSES.txt uninstall.sh sky-clans.desktop; do
	[ -f "$here/$f" ] || { echo "install.sh: $f is missing next to install.sh" >&2; exit 1; }
done

# A running game reads its data from the binary by path: replacing the file under it makes it read garbage and crash.
for exe in /proc/[0-9]*/exe; do
	target=$(readlink "$exe" 2>/dev/null) || continue
	if [ "${target% (deleted)}" = "$prefix/sky-clans.x86_64" ]; then
		echo "install.sh: Skies of Clans is running, close it first" >&2
		exit 1
	fi
done

# An earlier install is removed first, so files that a new version no longer ships do not linger.
if [ -f "$manifest" ] && [ -x "$prefix/uninstall.sh" ]; then
	"$prefix/uninstall.sh" --quiet
fi

mkdir -p "$prefix" "$apps" "$icons"
: > "$manifest.tmp"
record() { printf '%s\n' "$1" >> "$manifest.tmp"; }

for f in sky-clans.x86_64 "$webrtc_lib" icon.svg LICENSE THIRD_PARTY_LICENSES.txt uninstall.sh; do
	cp "$here/$f" "$prefix/$f"
	record "$prefix/$f"
done
[ -f "$here/README.txt" ] && cp "$here/README.txt" "$prefix/README.txt" && record "$prefix/README.txt"
chmod 755 "$prefix/sky-clans.x86_64" "$prefix/uninstall.sh"

cp "$here/icon.svg" "$icons/$APP_ID.svg"
record "$icons/$APP_ID.svg"

# Desktop entry with the absolute path of this install (Exec must not depend on $PATH).
# Mesa's software Vulkan driver (lavapipe) is hidden, so a graphics card without Vulkan gets OpenGL (M8-81).
sed -e "s|@EXEC@|env \"VK_LOADER_DRIVERS_DISABLE=*lvp*\" \"$prefix/sky-clans.x86_64\"|" -e "s|@ICON@|$APP_ID|" \
	"$here/sky-clans.desktop" > "$apps/$APP_ID.desktop"
chmod 644 "$apps/$APP_ID.desktop"
record "$apps/$APP_ID.desktop"

if [ ! -e "$bin_dir/sky-clans" ] && [ ! -L "$bin_dir/sky-clans" ]; then
	mkdir -p "$bin_dir"
	ln -s "$prefix/sky-clans.x86_64" "$bin_dir/sky-clans"
	record "$bin_dir/sky-clans"
fi

record "$manifest"
mv "$manifest.tmp" "$manifest"

echo "Skies of Clans installed to $prefix"
echo "Start it from the application menu or run: $prefix/sky-clans.x86_64"
echo "Remove it with: $prefix/uninstall.sh"
