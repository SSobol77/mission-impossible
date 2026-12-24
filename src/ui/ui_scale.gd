# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## UI scale by physical screen size (M6-08), autoload `UiScale`.
##
## Menus and the HUD are laid out in a 1920 × 1080 viewport (`canvas_items` stretch, `expand`).
## On a tablet (≥ 660 dp landscape height) that already gives ≥ 48 dp touch targets and readable
## text; on a phone (360–411 dp) the same layout would shrink to ~30 dp buttons and ~8 dp body
## text. UiScale raises the root window's `content_scale_factor` to
## `clamp(REFERENCE_DP_HEIGHT × (viewport height / 1080) / dp_height, 1, MAX_FACTOR)`, so a phone
## sees a smaller viewport (e.g. 1500 × 675 units on a 20:9 phone) with everything proportionally
## larger; screens must fit that size (checked by tools/probe_layout.tscn).
## The screen height in dp comes from the window height and the screen DPI (160 dpi = 1 dp/px).
## Desktop windows keep factor 1 unless the touch preview (`-- --touch`) or `dp_height_override`
## (tools, tests) emulates a phone.
extends Node

signal factor_changed(factor: float)

## Landscape height in dp at which the 1080-unit layout is used unscaled.
const REFERENCE_DP_HEIGHT: float = 660.0
## Project base viewport (display/window/size/viewport_*).
const BASE_WIDTH: float = 1920.0
const BASE_HEIGHT: float = 1080.0
const MAX_FACTOR: float = 2.0
## Desktop touch preview emulates a phone this many dp tall (matches TouchControls).
const PREVIEW_DP_HEIGHT: float = 380.0

## Emulated landscape height in dp (0 = measure the screen). Tools and tests set it.
var dp_height_override: float = 0.0
var factor: float = 1.0


func _ready() -> void:
	get_tree().root.size_changed.connect(apply)
	apply()


## Scale factor for a screen `dp_height` dp tall in landscape whose unscaled viewport is
## `viewport_height` units tall (1080 for 16:9 and wider; taller on 4:3 / 16:10 because of the
## `expand` aspect, which makes each unit physically smaller).
static func factor_for(dp_height: float, viewport_height: float = BASE_HEIGHT) -> float:
	if dp_height <= 0.0:
		return 1.0
	var units_per_base: float = maxf(viewport_height, BASE_HEIGHT) / BASE_HEIGHT
	return clampf(REFERENCE_DP_HEIGHT * units_per_base / dp_height, 1.0, MAX_FACTOR)


## Unscaled viewport height of a `window` with the project's base size and `expand` aspect.
static func base_viewport_height(window: Vector2) -> float:
	if window.x <= 0.0 or window.y <= 0.0:
		return BASE_HEIGHT
	return maxf(BASE_HEIGHT, BASE_WIDTH * window.y / window.x)


## Landscape height of the window in dp, or 0 when the UI should not scale (desktop window).
func dp_height() -> float:
	if dp_height_override > 0.0:
		return dp_height_override
	var window: Vector2i = DisplayServer.window_get_size()
	var short_side: float = float(mini(window.x, window.y))
	if OS.has_feature("mobile"):
		var dpi: int = DisplayServer.screen_get_dpi()
		return short_side / (float(dpi if dpi > 0 else 160) / 160.0)
	if OS.get_cmdline_user_args().has("--touch"):
		return PREVIEW_DP_HEIGHT
	return 0.0


## Emulates a screen `dp` tall (0 restores measuring) and applies the factor.
func emulate(dp: float) -> void:
	dp_height_override = dp
	apply()


## Recomputes the factor and applies it to the root window.
func apply() -> void:
	var window: Vector2 = Vector2(DisplayServer.window_get_size())
	var wanted: float = factor_for(dp_height(), base_viewport_height(window))
	if is_equal_approx(wanted, factor) and is_equal_approx(get_tree().root.content_scale_factor, wanted):
		return
	factor = wanted
	get_tree().root.content_scale_factor = factor
	factor_changed.emit(factor)
