# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Full-screen margin of a menu screen that keeps content inside the display safe area (M6-08).
##
## Starts from the theme's `ScreenMargin` margin (UiTheme.SCREEN_MARGIN_PX) and adds the safe-area insets (SafeArea) on
## each side; follows viewport resizes and simulated cutouts. The margin constants are overridden
## at runtime because the cutout is only known on the device (documented T1 exception,
## docs/assets/14-ui.md §7).
class_name SafeAreaMargin
extends MarginContainer

## Applied insets in viewport units (left, top, right, bottom), without the theme margin.
var insets: Vector4 = Vector4.ZERO


func _init() -> void:
	theme_type_variation = UiTheme.SCREEN_MARGIN
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _enter_tree() -> void:
	get_viewport().size_changed.connect(refresh)
	SafeArea.notifier().insets_changed.connect(refresh)
	refresh()


func _exit_tree() -> void:
	if SafeArea.notifier().insets_changed.is_connected(refresh):
		SafeArea.notifier().insets_changed.disconnect(refresh)
	if get_viewport().size_changed.is_connected(refresh):
		get_viewport().size_changed.disconnect(refresh)


## Re-reads the safe area and updates the margins.
func refresh() -> void:
	insets = SafeArea.insets(get_viewport())
	var base: float = float(UiTheme.SCREEN_MARGIN_PX)
	add_theme_constant_override(&"margin_left", roundi(base + insets.x))
	add_theme_constant_override(&"margin_top", roundi(base + insets.y))
	add_theme_constant_override(&"margin_right", roundi(base + insets.z))
	add_theme_constant_override(&"margin_bottom", roundi(base + insets.w))
