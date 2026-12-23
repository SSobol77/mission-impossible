# SPDX-License-Identifier: GPL-2.0-only
## Geometry of the on-screen touch controls (docs/06-controls-ux.md §1, UI-HUD-TOUCH).
##
## Pure computation: given viewport size, safe area, density, user size scale and handedness, it
## places the concentric radar/joystick, the round buttons and the throttle lever. Sizes are in dp;
## every target is at least 48 dp wide. The lever has three notches (slow, cruise, fast). The
## left-handed layout mirrors all controls inside the safe area.
class_name TouchLayout
extends RefCounted

## Named `TouchButton` because `Button` would clash with the built-in Control class.
enum TouchButton { FIRE = 0, SECONDARY = 1, LOOP = 2, SPECIAL = 3, PAUSE = 4 }

const MIN_TARGET_DP: float = 48.0
const MARGIN_DP: float = 20.0
const GAP_DP: float = 14.0
## Inset from the usable display edge, independent of the action-button margin.
const RADAR_INSET_DP: float = 4.0
const RADAR_RADIUS_DP: float = 92.0
const STICK_RADIUS_DP: float = 52.0
## Base button radii in dp (before the user scale). Diameters are >= MIN_TARGET_DP.
const RADIUS_DP: Dictionary[TouchButton, float] = {
	TouchButton.FIRE: 54.0,
	TouchButton.SECONDARY: 36.0,
	TouchButton.LOOP: 28.0,
	TouchButton.SPECIAL: 36.0,
	TouchButton.PAUSE: 26.0,
}
## Throttle lever (width, height); on low screens it gets shorter, but never below three 40 dp notches.
const LEVER_DP: Vector2 = Vector2(52.0, 142.0)
const LEVER_MIN_HEIGHT_DP: float = 120.0
## Height of the tallest column of controls in landscape: 2nd, special and loop with their gaps.
const COLUMN_DP: float = MARGIN_DP + 4.0 * GAP_DP + 72.0 + 72.0 + 56.0
const MIN_SCALE: float = 0.8
const MAX_SCALE: float = 1.3

var viewport_size: Vector2
var safe_rect: Rect2
var px_per_dp: float
var scale: float
var left_handed: bool

## TouchButton -> centre (viewport px) and radius (viewport px).
var centers: Dictionary[TouchButton, Vector2] = {}
var radii: Dictionary[TouchButton, float] = {}
var radar_center: Vector2
var radar_radius: float
var stick_center: Vector2
var stick_radius: float
var lever_rect: Rect2


func _init(size: Vector2, safe: Rect2, density_px_per_dp: float, user_scale: float = 1.0, mirror: bool = false) -> void:
	viewport_size = size
	safe_rect = safe if safe.has_area() else Rect2(Vector2.ZERO, size)
	px_per_dp = maxf(density_px_per_dp, 0.1)
	# On a low screen (large display size setting) the largest user scale would push controls off the top.
	var fitting: float = safe_rect.size.y / (px_per_dp * COLUMN_DP)
	scale = maxf(minf(clampf(user_scale, MIN_SCALE, MAX_SCALE), fitting), MIN_SCALE)
	left_handed = mirror
	_compute()


## Viewport pixels per dp for a screen of `screen_dpi` shown in a window `window_height_px` tall
## whose viewport is `viewport_height` units tall (stretch mode canvas_items). Android/iOS
## define 1 dp = 1 px at 160 dpi.
static func density(screen_dpi: int, window_height_px: float, viewport_height: float) -> float:
	var dpi: float = float(screen_dpi) if screen_dpi > 0 else 160.0
	var px_per_dp_screen: float = dpi / 160.0
	if window_height_px <= 0.0:
		return px_per_dp_screen
	return px_per_dp_screen * viewport_height / window_height_px


## TouchButton under `point`, or -1. Hit area is the circle grown to the 48 dp minimum if smaller.
func button_at(point: Vector2) -> int:
	for button: TouchButton in centers:
		var hit: float = maxf(radii[button], MIN_TARGET_DP * 0.5 * px_per_dp)
		if point.distance_to(centers[button]) <= hit:
			return button
	return -1


func in_stick_zone(point: Vector2) -> bool:
	return point.distance_to(stick_center) <= stick_radius and button_at(point) < 0


func on_lever(point: Vector2) -> bool:
	return lever_rect.has_point(point)


## Notch of the lever at height `y`: +1 fast (upper third), 0 cruise, -1 slow (lower third).
func lever_notch(y: float) -> int:
	var share: float = (y - lever_rect.position.y) / maxf(lever_rect.size.y, 1.0)
	return 1 - clampi(floori(share * 3.0), 0, 2)


## Centre of the lever's knob at `notch`.
func lever_knob(notch: int) -> Vector2:
	return lever_rect.get_center() - Vector2(0.0, float(clampi(notch, -1, 1)) * lever_rect.size.y / 3.0)


func _dp(value: float) -> float:
	return value * px_per_dp * scale


func _compute() -> void:
	for button: TouchButton in RADIUS_DP:
		# The user may shrink controls to 80 %, but never below the 48 dp minimum target.
		radii[button] = maxf(_dp(RADIUS_DP[button]), MIN_TARGET_DP * 0.5 * px_per_dp)
	var m: float = _dp(MARGIN_DP)
	var gap: float = _dp(GAP_DP)
	var available_radius: float = maxf((minf(safe_rect.size.x, safe_rect.size.y) - 2.0 * m) * 0.5, 0.0)
	var portrait: bool = safe_rect.size.y > safe_rect.size.x
	var side_extent: float = radii[TouchButton.FIRE]
	if not portrait:
		side_extent += gap + radii[TouchButton.SECONDARY] + radii[TouchButton.SPECIAL]
	var side_radius: float = maxf((safe_rect.size.x - 2.0 * m - 2.0 * side_extent - gap) * 0.5, 0.0)
	radar_radius = minf(_dp(RADAR_RADIUS_DP), minf(available_radius, side_radius))
	stick_radius = minf(_dp(STICK_RADIUS_DP), radar_radius * 0.65)
	var inset: float = RADAR_INSET_DP * px_per_dp
	radar_center = Vector2(safe_rect.position.x + inset + radar_radius, safe_rect.end.y - inset - radar_radius)
	stick_center = radar_center
	var right: float = safe_rect.end.x
	var bottom: float = safe_rect.end.y
	var fire: Vector2
	var secondary: Vector2
	var special: Vector2
	var loop: Vector2
	var lever: Vector2 = _dp(1.0) * LEVER_DP
	lever.x = maxf(lever.x, MIN_TARGET_DP * px_per_dp)
	var lever_x: float
	var lever_bottom: float
	if portrait:
		var action_x: float = right - m - radii[TouchButton.FIRE]
		fire = Vector2(action_x, bottom - m - radii[TouchButton.FIRE])
		secondary = Vector2(action_x, fire.y - radii[TouchButton.FIRE] - gap - radii[TouchButton.SECONDARY])
		special = Vector2(action_x, secondary.y - radii[TouchButton.SECONDARY] - gap - radii[TouchButton.SPECIAL])
		loop = Vector2(action_x, special.y - radii[TouchButton.SPECIAL] - gap - radii[TouchButton.LOOP])
		lever_x = action_x
		lever_bottom = loop.y - radii[TouchButton.LOOP] - gap
	else:
		fire = Vector2(right - m - radii[TouchButton.FIRE], bottom - m - radii[TouchButton.FIRE])
		secondary = Vector2(
			fire.x - radii[TouchButton.FIRE] - gap - radii[TouchButton.SECONDARY],
			fire.y + radii[TouchButton.FIRE] - radii[TouchButton.SECONDARY]
		)
		special = Vector2(
			secondary.x, secondary.y - radii[TouchButton.SECONDARY] - gap - radii[TouchButton.SPECIAL] - gap
		)
		loop = Vector2(special.x, special.y - radii[TouchButton.SPECIAL] - gap - radii[TouchButton.LOOP])
		lever_x = right - m - lever.x * 0.5
		lever_bottom = fire.y - radii[TouchButton.FIRE] - gap
	var lever_room: float = lever_bottom - safe_rect.position.y - m
	lever.y = clampf(lever_room, LEVER_MIN_HEIGHT_DP * px_per_dp, maxf(lever.y, LEVER_MIN_HEIGHT_DP * px_per_dp))
	lever_rect = Rect2(Vector2(lever_x - lever.x * 0.5, lever_bottom - lever.y), lever)
	var pause: Vector2 = safe_rect.position + Vector2.ONE * (m + radii[TouchButton.PAUSE])
	centers = {
		TouchButton.FIRE: fire,
		TouchButton.SECONDARY: secondary,
		TouchButton.SPECIAL: special,
		TouchButton.LOOP: loop,
		TouchButton.PAUSE: pause,
	}
	if left_handed:
		_mirror()


func _mirror() -> void:
	var axis: float = safe_rect.position.x + safe_rect.end.x
	# Everything mirrors, pause included: top-left would collide with the throttle lever that now
	# sits on the left edge.
	for button: TouchButton in centers:
		centers[button] = Vector2(axis - centers[button].x, centers[button].y)
	lever_rect.position.x = axis - lever_rect.end.x
	radar_center.x = axis - radar_center.x
	stick_center.x = axis - stick_center.x
