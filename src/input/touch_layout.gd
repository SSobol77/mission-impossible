# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Geometry of the on-screen touch controls (docs/06-controls-ux.md §1, UI-HUD-TOUCH).
##
## Pure computation: given viewport size, safe area, density, user size scale and handedness, it
## places the concentric radar/joystick, the round buttons and the throttle lever. Sizes are in dp;
## every target is at least 48 dp wide. The lever has three notches (slow, cruise, fast). The
## left-handed layout mirrors all controls inside the safe area.
class_name TouchLayout
extends RefCounted

## Named `TouchButton` because `Button` would clash with the built-in Control class.
enum TouchButton { FIRE = 0, SECONDARY = 1, SPECIAL = 2, PAUSE = 3, VIEW = 4 }

const MIN_TARGET_DP: float = 48.0
## Sizes measured in the owner's picture (M8-19), which stands for a phone 411 dp high.
const MARGIN_DP: float = 22.0
const GAP_DP: float = 13.0
## Free room between the secondary and the special button.
const COLUMN_GAP_DP: float = 20.0
## Free room between the pause and the view button.
const VIEW_GAP_DP: float = 11.0
## Inset of the stick from the side and the bottom edge, and of the pause button from the side edge: close to the
## corner, so that the hands leave the picture free (owner's request, M8-26).
const RADAR_INSET_DP: float = 4.0
const PAUSE_SIDE_DP: float = 10.0
## Share of a control's radius that has to stay clear of a camera hole when it moves into the strip beside the hole.
const CUTOUT_CLEAR_SHARE: float = 0.92
## Steps in which a control is tried between the edge of the screen and the safe area.
const EDGE_STEPS: int = 16
const RADAR_RADIUS_DP: float = 118.0
## Inner ring: the zone in which a finger takes the stick, as a share of the radar radius.
const STICK_SHARE: float = 0.5685
## Finger travel for the full deflection (smaller than the ring, so that a flick stays short).
const TRAVEL_DP: float = 52.0
## Base button radii in dp (before the user scale). Diameters are >= MIN_TARGET_DP.
const RADIUS_DP: Dictionary[TouchButton, float] = {
	TouchButton.FIRE: 73.0,
	TouchButton.SECONDARY: 48.0,
	TouchButton.SPECIAL: 33.0,
	TouchButton.PAUSE: 35.5,
	TouchButton.VIEW: 27.0,
}
## Throttle lever (width, height); in portrait it may get shorter, but never below three 40 dp notches.
const LEVER_DP: Vector2 = Vector2(70.0, 185.0)
const LEVER_RIGHT_DP: float = 24.0
const LEVER_MIN_HEIGHT_DP: float = 120.0
## Free strip above the lever: the clock and the stars.
const LEVER_TOP_DP: float = 45.0
## Room that the controls need in landscape: height of the lever and fire column; width of stick, buttons and
## the status panel between them.
const COLUMN_DP: float = MARGIN_DP + 146.0 + GAP_DP + 185.0 + LEVER_TOP_DP
const ROW_DP: float = 2.0 * RADAR_RADIUS_DP + MARGIN_DP + 146.0 + GAP_DP + 96.0 + 220.0
const MIN_SCALE: float = 0.8
const MAX_SCALE: float = 1.3
## Lowest scale on a low screen (large display size setting), whatever the user chose.
const FITTING_SCALE: float = 0.6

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
## Finger travel for the full deflection of the stick (viewport px).
var stick_travel: float
var lever_rect: Rect2


## `cutouts` are the camera holes and notches (viewport px) where the display names them. Then the stick, pause and
## view may stand beside them in the strip outside `safe`; without them they keep to the safe area.
func _init(
	size: Vector2,
	safe: Rect2,
	density_px_per_dp: float,
	user_scale: float = 1.0,
	mirror: bool = false,
	cutouts: Array[Rect2] = []
) -> void:
	viewport_size = size
	safe_rect = safe if safe.has_area() else Rect2(Vector2.ZERO, size)
	px_per_dp = maxf(density_px_per_dp, 0.1)
	scale = clampf(user_scale, MIN_SCALE, MAX_SCALE)
	if safe_rect.size.x >= safe_rect.size.y:
		# On a low or narrow screen the controls shrink together, so the picture stays the same.
		var fitting: float = minf(safe_rect.size.y / COLUMN_DP, safe_rect.size.x / ROW_DP) / px_per_dp
		scale = maxf(minf(scale, fitting), FITTING_SCALE)
	left_handed = mirror
	_compute()
	if not cutouts.is_empty():
		_move_to_edge(cutouts)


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
	var margin: float = _dp(MARGIN_DP)
	var gap: float = _dp(GAP_DP)
	var lever: Vector2 = _dp(1.0) * LEVER_DP
	lever.x = maxf(lever.x, MIN_TARGET_DP * px_per_dp)
	var fire: Vector2 = safe_rect.end - Vector2.ONE * (margin + radii[TouchButton.FIRE])
	var secondary: Vector2
	var special: Vector2
	var lever_x: float
	var lever_bottom: float
	if safe_rect.size.y > safe_rect.size.x:
		secondary = Vector2(fire.x, fire.y - radii[TouchButton.FIRE] - gap - radii[TouchButton.SECONDARY])
		special = Vector2(fire.x, secondary.y - radii[TouchButton.SECONDARY] - gap - radii[TouchButton.SPECIAL])
		lever_x = fire.x
		lever_bottom = special.y - radii[TouchButton.SPECIAL] - gap
		var beside: float = safe_rect.size.x - margin - 2.0 * radii[TouchButton.FIRE] - gap
		radar_radius = minf(_dp(RADAR_RADIUS_DP), beside * 0.5 - RADAR_INSET_DP * px_per_dp)
	else:
		secondary = Vector2(
			fire.x - radii[TouchButton.FIRE] - gap - radii[TouchButton.SECONDARY],
			fire.y + radii[TouchButton.FIRE] - radii[TouchButton.SECONDARY]
		)
		special = Vector2(
			secondary.x, secondary.y - radii[TouchButton.SECONDARY] - _dp(COLUMN_GAP_DP) - radii[TouchButton.SPECIAL]
		)
		lever_x = safe_rect.end.x - _dp(LEVER_RIGHT_DP) - lever.x * 0.5
		lever_bottom = fire.y - radii[TouchButton.FIRE] - gap
		radar_radius = _dp(RADAR_RADIUS_DP)
	stick_radius = radar_radius * STICK_SHARE
	stick_travel = minf(_dp(TRAVEL_DP), stick_radius)
	var inset: float = RADAR_INSET_DP * px_per_dp
	radar_center = Vector2(safe_rect.position.x + inset + radar_radius, safe_rect.end.y - inset - radar_radius)
	stick_center = radar_center
	var room: float = lever_bottom - safe_rect.position.y - margin
	lever.y = clampf(room, LEVER_MIN_HEIGHT_DP * px_per_dp, maxf(lever.y, LEVER_MIN_HEIGHT_DP * px_per_dp))
	lever_rect = Rect2(Vector2(lever_x - lever.x * 0.5, lever_bottom - lever.y), lever)
	var pause: Vector2 = (
		safe_rect.position + Vector2(_dp(PAUSE_SIDE_DP), margin) + Vector2.ONE * radii[TouchButton.PAUSE]
	)
	# Under the pause button, above the stick: away from the view ahead and from the buttons that shoot.
	var below: float = radii[TouchButton.PAUSE] + _dp(VIEW_GAP_DP) + radii[TouchButton.VIEW]
	centers = {
		TouchButton.FIRE: fire,
		TouchButton.SECONDARY: secondary,
		TouchButton.SPECIAL: special,
		TouchButton.VIEW: pause + Vector2(0.0, below),
		TouchButton.PAUSE: pause,
	}
	if left_handed:
		_mirror()


## Moves pause and view, then the stick, from the safe area towards the edge of the screen, as far as the cutouts allow.
func _move_to_edge(cutouts: Array[Rect2]) -> void:
	var strip: float = viewport_size.x - safe_rect.end.x if left_handed else -safe_rect.position.x
	if is_zero_approx(strip):
		return
	var pause: Vector2 = centers[TouchButton.PAUSE]
	var view: Vector2 = centers[TouchButton.VIEW]
	for step: int in EDGE_STEPS:
		var shift: Vector2 = Vector2(strip * (1.0 - float(step) / EDGE_STEPS), 0.0)
		if (
			_clear_of(cutouts, pause + shift, radii[TouchButton.PAUSE])
			and _clear_of(cutouts, view + shift, radii[TouchButton.VIEW])
		):
			centers[TouchButton.PAUSE] = pause + shift
			centers[TouchButton.VIEW] = view + shift
			break
	var view_room: float = radar_radius + radii[TouchButton.VIEW]
	for step: int in EDGE_STEPS:
		var centre: Vector2 = radar_center + Vector2(strip * (1.0 - float(step) / EDGE_STEPS), 0.0)
		if (
			_clear_of(cutouts, centre, radar_radius)
			and centre.distance_to(centers[TouchButton.VIEW]) >= view_room
			and centre.distance_to(centers[TouchButton.PAUSE]) >= radar_radius + radii[TouchButton.PAUSE]
		):
			radar_center = centre
			stick_center = centre
			break


static func _clear_of(cutouts: Array[Rect2], centre: Vector2, radius: float) -> bool:
	for cutout: Rect2 in cutouts:
		if centre.distance_to(centre.clamp(cutout.position, cutout.end)) < radius * CUTOUT_CLEAR_SHARE:
			return false
	return true


func _mirror() -> void:
	var axis: float = safe_rect.position.x + safe_rect.end.x
	# Everything mirrors, pause included: top-left would collide with the throttle lever that now
	# sits on the left edge.
	for button: TouchButton in centers:
		centers[button] = Vector2(axis - centers[button].x, centers[button].y)
	lever_rect.position.x = axis - lever_rect.end.x
	radar_center.x = axis - radar_center.x
	stick_center.x = axis - stick_center.x
