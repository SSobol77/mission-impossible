# SPDX-License-Identifier: GPL-2.0-only
## Geometry of the on-screen touch controls (docs/06-controls-ux.md §1, UI-HUD-TOUCH).
##
## Pure computation: given the viewport size, the safe area (notches, cut-outs) in viewport
## coordinates, the density (viewport pixels per dp), the user size scale and handedness, it
## places the floating-stick zone and the round buttons. Sizes are in dp so a button has the
## same physical size on every phone; every touch target is at least 48 dp.
## Right-handed layout: stick on the left, buttons bottom-right, altitude buttons stacked on the
## right edge, pause top-left. Left-handed mirrors all of it horizontally inside the safe area.
class_name TouchLayout
extends RefCounted

## Named `TouchButton` because `Button` would clash with the built-in Control class.
enum TouchButton { FIRE = 0, SECONDARY = 1, ALTITUDE_UP = 2, ALTITUDE_DOWN = 3, SPECIAL = 4, PAUSE = 5 }

const MIN_TARGET_DP: float = 48.0
const MARGIN_DP: float = 20.0
const GAP_DP: float = 14.0
const STICK_RADIUS_DP: float = 64.0
## Base button radii in dp (before the user scale). Diameters are >= MIN_TARGET_DP.
const RADIUS_DP: Dictionary[TouchButton, float] = {
	TouchButton.FIRE: 54.0,
	TouchButton.SECONDARY: 36.0,
	TouchButton.ALTITUDE_UP: 32.0,
	TouchButton.ALTITUDE_DOWN: 32.0,
	TouchButton.SPECIAL: 36.0,
	TouchButton.PAUSE: 26.0,
}
## Stick zone: left share of the safe area width; top share excluded (pause, objectives).
const STICK_ZONE_WIDTH_SHARE: float = 0.45
const STICK_ZONE_TOP_SHARE: float = 0.2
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
var stick_zone: Rect2
var stick_radius: float


func _init(size: Vector2, safe: Rect2, density_px_per_dp: float, user_scale: float = 1.0, mirror: bool = false) -> void:
	viewport_size = size
	safe_rect = safe if safe.has_area() else Rect2(Vector2.ZERO, size)
	px_per_dp = maxf(density_px_per_dp, 0.1)
	scale = clampf(user_scale, MIN_SCALE, MAX_SCALE)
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
	return stick_zone.has_point(point) and button_at(point) < 0


## Moves a stick origin so the whole stick base stays inside the safe area.
func clamp_stick_origin(point: Vector2) -> Vector2:
	var lo: Vector2 = safe_rect.position + Vector2.ONE * stick_radius
	var hi: Vector2 = safe_rect.end - Vector2.ONE * stick_radius
	return Vector2(clampf(point.x, lo.x, maxf(lo.x, hi.x)), clampf(point.y, lo.y, maxf(lo.y, hi.y)))


func _dp(value: float) -> float:
	return value * px_per_dp * scale


func _compute() -> void:
	for button: TouchButton in RADIUS_DP:
		# The user may shrink controls to 80 %, but never below the 48 dp minimum target.
		radii[button] = maxf(_dp(RADIUS_DP[button]), MIN_TARGET_DP * 0.5 * px_per_dp)
	stick_radius = _dp(STICK_RADIUS_DP)
	var m: float = _dp(MARGIN_DP)
	var gap: float = _dp(GAP_DP)
	var right: float = safe_rect.end.x
	var bottom: float = safe_rect.end.y
	var fire: Vector2 = Vector2(right - m - radii[TouchButton.FIRE], bottom - m - radii[TouchButton.FIRE])
	var secondary: Vector2 = Vector2(
		fire.x - radii[TouchButton.FIRE] - gap - radii[TouchButton.SECONDARY],
		fire.y + radii[TouchButton.FIRE] - radii[TouchButton.SECONDARY]
	)
	var special: Vector2 = Vector2(
		secondary.x, secondary.y - radii[TouchButton.SECONDARY] - gap - radii[TouchButton.SPECIAL] - gap
	)
	var alt_down: Vector2 = Vector2(
		right - m - radii[TouchButton.ALTITUDE_DOWN],
		fire.y - radii[TouchButton.FIRE] - gap - radii[TouchButton.ALTITUDE_DOWN]
	)
	var alt_up: Vector2 = Vector2(
		alt_down.x, alt_down.y - radii[TouchButton.ALTITUDE_DOWN] - gap - radii[TouchButton.ALTITUDE_UP]
	)
	var pause: Vector2 = safe_rect.position + Vector2.ONE * (m + radii[TouchButton.PAUSE])
	centers = {
		TouchButton.FIRE: fire,
		TouchButton.SECONDARY: secondary,
		TouchButton.SPECIAL: special,
		TouchButton.ALTITUDE_DOWN: alt_down,
		TouchButton.ALTITUDE_UP: alt_up,
		TouchButton.PAUSE: pause,
	}
	var top: float = safe_rect.position.y + safe_rect.size.y * STICK_ZONE_TOP_SHARE
	stick_zone = Rect2(safe_rect.position.x, top, safe_rect.size.x * STICK_ZONE_WIDTH_SHARE, safe_rect.end.y - top)
	if left_handed:
		_mirror()


func _mirror() -> void:
	var axis: float = safe_rect.position.x + safe_rect.end.x
	# Everything mirrors, pause included: top-left would collide with the altitude buttons that now
	# sit on the left edge.
	for button: TouchButton in centers:
		centers[button] = Vector2(axis - centers[button].x, centers[button].y)
	stick_zone = Rect2(axis - stick_zone.end.x, stick_zone.position.y, stick_zone.size.x, stick_zone.size.y)
