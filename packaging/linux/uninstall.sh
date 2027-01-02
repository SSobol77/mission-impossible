#!/bin/sh
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
# Removes a user-local Skies of Clans install made by install.sh (M8-02): exactly the paths listed in
# $XDG_DATA_HOME/sky-clans/installed-files.txt, then the directories install.sh created if they are
# empty. Saves and settings (~/.local/share/godot/app_userdata/Sky Clans) are kept unless --purge.
# Usage: ~/.local/share/sky-clans/uninstall.sh [--purge] [--quiet]
set -eu

data_home=${XDG_DATA_HOME:-"$HOME/.local/share"}
prefix="$data_home/sky-clans"
manifest="$prefix/installed-files.txt"
purge=0
quiet=0
for arg in "$@"; do
	case "$arg" in
		--purge) purge=1 ;;
		--quiet) quiet=1 ;;
		*) echo "uninstall.sh: unknown option $arg" >&2; exit 2 ;;
	esac
done

[ -f "$manifest" ] || { echo "uninstall.sh: no Skies of Clans install found ($manifest)" >&2; exit 1; }

# Only paths inside the user's home are ever removed, whatever the manifest says.
while IFS= read -r path; do
	case "$path" in
		"$HOME"/*) ;;
		*) echo "uninstall.sh: skipping $path (outside \$HOME)" >&2; continue ;;
	esac
	if [ -L "$path" ] || [ -f "$path" ]; then
		rm -f -- "$path"
	fi
done < "$manifest"
rm -f -- "$manifest"

# Flight logs that the game wrote next to its binary (M8-108); an upgrade (--quiet) keeps them.
[ "$quiet" = 1 ] || rm -f -- "$prefix"/flight_log*.csv "$prefix"/flight_log*.csv.gz

rmdir "$prefix" 2>/dev/null || true
rmdir "$data_home/icons/hicolor/scalable/apps" "$data_home/icons/hicolor/scalable" \
	"$data_home/icons/hicolor" "$data_home/icons" 2>/dev/null || true
rmdir "$data_home/applications" 2>/dev/null || true
rmdir "$HOME/.local/bin" 2>/dev/null || true

if [ "$purge" = 1 ]; then
	rm -rf -- "$data_home/godot/app_userdata/Sky Clans"
	# Godot creates these parents on first run; drop them only when no other game uses them.
	rmdir "$data_home/godot/app_userdata" "$data_home/godot" 2>/dev/null || true
fi
[ "$quiet" = 1 ] || echo "Skies of Clans removed."
