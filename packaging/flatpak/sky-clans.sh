#!/bin/sh
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
# Flatpak launcher (/app/bin/sky-clans). The sandbox gets the Wayland socket, and the X11 socket only
# when no Wayland compositor runs (--socket=fallback-x11), so Godot is pointed at Wayland whenever the
# session has one; Godot falls back to the other display drivers if that fails.
if [ -n "${WAYLAND_DISPLAY:-}" ]; then
	exec /app/lib/sky-clans/sky-clans.x86_64 --display-driver wayland "$@"
fi
exec /app/lib/sky-clans/sky-clans.x86_64 "$@"
