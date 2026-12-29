#!/bin/sh
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
# Flatpak launcher (/app/bin/sky-clans). The sandbox gets the Wayland socket, and the X11 socket only
# when no Wayland compositor runs (--socket=fallback-x11), so Godot is pointed at Wayland whenever the
# session has one; Godot falls back to the other display drivers if that fails.
# Mesa's software Vulkan driver (lavapipe) is hidden, so a graphics card without Vulkan gets OpenGL (M8-81).
export VK_LOADER_DRIVERS_DISABLE="${VK_LOADER_DRIVERS_DISABLE:-*lvp*}"
if [ -n "${WAYLAND_DISPLAY:-}" ]; then
	exec /app/lib/sky-clans/sky-clans.x86_64 --display-driver wayland "$@"
fi
exec /app/lib/sky-clans/sky-clans.x86_64 "$@"
