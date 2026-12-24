# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
class_name Accessibility
extends RefCounted
## Accessibility options that change presentation everywhere (M7-09, docs/06-controls-ux.md §4).
## `Settings` calls `apply()` at start-up and whenever an `accessibility/*` value changes; UI and
## world views read the static state here instead of the settings file every frame.
##
## - Colour-blind mode: team colours switch from Blue/Red to Blue/Orange (Okabe-Ito palette, safe for
##   protanopia, deuteranopia and tritanopia), and views add shape markers (see `shapes_enabled`).
## - Text scale: every font size of the project theme is multiplied (base sizes are remembered, so
##   repeated changes never compound).

## Colour roles. Normal mode keeps each view's own colour; colour-blind mode replaces it by role.
enum Role { BLUE = 0, RED = 1, OBJECTIVE = 2, DANGER = 3 }

## Okabe-Ito: sky blue, vermillion (reads as orange), yellow, reddish purple.
const COLORBLIND: Array[Color] = [
	Color(0.337, 0.706, 0.914),
	Color(0.835, 0.369, 0.0),
	Color(0.941, 0.894, 0.259),
	Color(0.8, 0.475, 0.655),
]
const TEXT_SCALE_MIN: float = 0.8
const TEXT_SCALE_MAX: float = 1.5
## Sizes above this are titles and headings, already large: they are not enlarged further, so
## a 150 % scale does not break short headings into one word per line.
const SCALE_CAP_SIZE: int = 48
## Theme types whose size is part of a fixed layout (campaign map node labels on a 5 × 5 grid).
const FIXED_SIZE_TYPES: Array[StringName] = [&"MapNodeButton"]
const BASE_SIZES_META: StringName = &"_accessibility_base_font_sizes"
const BASE_DEFAULT_META: StringName = &"_accessibility_base_default_font_size"

static var colorblind: bool = false
static var text_scale: float = 1.0


## Applies every presentation option; `values` holds `accessibility/*` keys (missing keys keep
## their current value).
static func apply(values: Dictionary) -> void:
	if values.has(&"colorblind_mode"):
		var on: bool = values[&"colorblind_mode"]
		colorblind = on
	if values.has(&"text_scale"):
		var scale: float = values[&"text_scale"]
		set_text_scale(scale)


## The colour for `role`: `normal` unless colour-blind mode is on.
static func pick(normal: Color, role: Role) -> Color:
	if not colorblind:
		return normal
	var out: Color = COLORBLIND[role]
	out.a = normal.a
	return out


## True when views should add shape markers that do not rely on colour (enemy triangles, rings).
static func shapes_enabled() -> bool:
	return colorblind


static func set_text_scale(value: float, theme: Theme = null) -> void:
	text_scale = clampf(value, TEXT_SCALE_MIN, TEXT_SCALE_MAX)
	var target: Theme = theme if theme != null else ThemeDB.get_project_theme()
	if target != null:
		scale_theme_fonts(target, text_scale)


## Multiplies every font size of `theme` (and its default size) by `factor`, from the sizes the
## theme had the first time it was scaled.
static func scale_theme_fonts(theme: Theme, factor: float) -> void:
	if not theme.has_meta(BASE_SIZES_META):
		var base: Dictionary = {}
		for type: StringName in theme.get_font_size_type_list():
			for name: StringName in theme.get_font_size_list(type):
				base[[type, name]] = theme.get_font_size(name, type)
		theme.set_meta(BASE_SIZES_META, base)
		theme.set_meta(BASE_DEFAULT_META, theme.default_font_size)
	var sizes: Dictionary = theme.get_meta(BASE_SIZES_META)
	for entry: Variant in sizes:
		var pair: Array = entry
		var type: StringName = pair[0]
		var name: StringName = pair[1]
		var size: int = sizes[entry]
		var scaled: int = size if type in FIXED_SIZE_TYPES else scaled_size(size, factor)
		theme.set_font_size(name, type, scaled)
	var default_size: int = theme.get_meta(BASE_DEFAULT_META)
	if default_size > 0:
		theme.default_font_size = scaled_size(default_size, factor)


## `size × factor`, but never above `max(size, SCALE_CAP_SIZE)` (and never below 1).
static func scaled_size(size: int, factor: float) -> int:
	return clampi(roundi(size * factor), 1, maxi(size, SCALE_CAP_SIZE))
