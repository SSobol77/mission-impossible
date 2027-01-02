# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## UI-HUD gunsight (M8-10, docs/assets/14-ui.md): shows where the fixed gun shoots and where to turn.
##
## - Reticle: ring on the flight path, along which the guns fire. In the view from behind it stands at the distance of
##   the target (M8-79), so the ring lies over what the rounds hit there; the view from above does not reach that far
##   and keeps it at a fixed distance.
## - Pipper: diamond at the same distance in the lead direction, joined to the reticle by a line: on the target when it
##   stands still, ahead of it when it moves. Diamond inside the ring = lined up.
## - Cross on the ground: where the rounds go in while diving.
## - Below the ring: distance, or an arrow with the height difference when the target is above or below
##   the flight path (arrow up = climb, arrow down = dive).
## - Rounds would hit now: second ring and the alert colour.
## - Arc around the reticle: lock progress of the missile seeker; a closed square = locked.
## States differ in shape, so colour is never the only cue. Presentation only.
class_name HudGunsight
extends Control

## Distance ahead of the aircraft at which reticle and pipper are placed in the view from above (m).
const SIGHT_DISTANCE: float = 15.0
## View from behind: distance without a target, the nearest one, and how fast the sight goes over to another (1/s).
const FREE_DISTANCE: float = 400.0
const NEAREST: float = 60.0
const DISTANCE_RATE: float = 8.0
const PICK_INTERVAL_S: float = 0.1
const RING_RADIUS: float = 28.0
const EYE_RADIUS: float = 5.0
const READY_RADIUS: float = 35.0
const LOCK_RADIUS: float = 43.0
const PIPPER_RADIUS: float = 11.0
const TICK: float = 9.0
const LINE: float = 2.5
## Dark outline around every line, readable on snow and water.
const OUTLINE: float = 2.5
const SEGMENTS: int = 28
const LABEL_SIZE: int = 22
const LABEL_OFFSET: float = 50.0
const ARROW: float = 9.0
const LABEL_CACHE_MAX: int = 128

## The sight stands at the distance of the target (view from behind).
var at_target: bool = false:
	set(value):
		at_target = value
		sight_distance = _wanted_distance()
## Distance ahead (m) at which reticle and pipper are drawn.
var sight_distance: float = SIGHT_DISTANCE
## A label beside the sight already names the target with its distance (`SightLabel`).
var has_label: bool = false
## The sight is hidden above this row of the screen, where the compass stands.
var top_edge: float = -INF
var aircraft: Aircraft
var camera: Camera3D
var sight: GunSight = GunSight.new()
## State of the last frame (tests): screen places and whether the sight is shown.
var is_active: bool = false
var reticle_point: Vector2 = Vector2.ZERO
var pipper_point: Vector2 = Vector2.ZERO
## Place on the ground that the guns point at in a dive; INF without one.
var impact_point: Vector2 = Vector2.INF

var _since_pick: float = PICK_INTERVAL_S
var _batch: TriangleBatch = TriangleBatch.new()
var _labels: Dictionary[String, TextLine] = {}
var _draw_usec: int = 0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func bind(p_aircraft: Aircraft, p_camera: Camera3D) -> void:
	aircraft = p_aircraft
	camera = p_camera


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	var t0: int = Time.get_ticks_usec()
	_since_pick += delta
	_update_state(delta)
	queue_redraw()
	_draw_usec += Time.get_ticks_usec() - t0


## CPU time spent since the last call (HUD budget accounting).
func take_draw_usec() -> int:
	var spent: int = _draw_usec
	_draw_usec = 0
	return spent


## Canvas rectangle of the reticle with its label, which the edge arrows keep clear of; empty while hidden.
func area() -> Rect2:
	if not is_active:
		return Rect2()
	var top_left: Vector2 = reticle_point - Vector2.ONE * LOCK_RADIUS
	return Rect2(top_left, Vector2(LOCK_RADIUS * 2.0, LOCK_RADIUS + LABEL_OFFSET + LABEL_SIZE))


## Text below the reticle: distance, or the height difference when the target is above or below the path.
func label_text() -> String:
	match sight.status:
		GunSight.Status.NO_TARGET:
			return ""
		GunSight.Status.CLIMB, GunSight.Status.DIVE:
			return OffscreenIndicators.distance_text(absf(sight.height_difference))
	return "" if has_label else OffscreenIndicators.distance_text(sight.distance)


func _update_state(delta: float) -> void:
	is_active = _can_show()
	if not is_active:
		sight.clear()
		_since_pick = PICK_INTERVAL_S
		return
	var muzzle: MuzzleState = aircraft.muzzle_now()
	if _since_pick >= PICK_INTERVAL_S:
		_since_pick = 0.0
		sight.pick(aircraft.primary_gun, muzzle, aircraft.aim_targets())
	sight.update(aircraft.primary_gun, muzzle)
	# Over the reciprocal, in which the place on the screen moves evenly.
	var share: float = 1.0 - exp(-delta * DISTANCE_RATE)
	sight_distance = 1.0 / lerpf(1.0 / sight_distance, 1.0 / _wanted_distance(), share)
	# The interpolated transform keeps the reticle steady between physics ticks.
	var origin: Vector3 = aircraft.get_global_transform_interpolated().origin
	var nose: Vector3 = aircraft.shown_nose()
	if camera.is_position_behind(origin + nose * sight_distance):
		# The player looks back.
		is_active = false
		return
	reticle_point = camera.unproject_position(origin + nose * sight_distance)
	if reticle_point.y < top_edge:
		is_active = false
		return
	var flat: Vector2 = AimSolver.flat_of(nose).rotated(sight.lead_offset)
	var elevation: float = AimSolver.elevation_of(nose) + sight.lead_elevation
	var lead: Vector3 = Vector3(flat.x * cos(elevation), sin(elevation), flat.y * cos(elevation))
	pipper_point = camera.unproject_position(origin + lead * sight_distance)
	_update_impact(origin, nose)


func _wanted_distance() -> float:
	if not at_target:
		return SIGHT_DISTANCE
	if sight.status == GunSight.Status.NO_TARGET:
		return FREE_DISTANCE
	return maxf(Vector2(sight.distance, sight.height_difference).length(), NEAREST)


func _can_show() -> bool:
	return (
		aircraft != null
		and camera != null
		and aircraft.primary_gun != null
		and aircraft.projectile_pool != null
		and not aircraft.is_destroyed()
		and aircraft.flight.can_aim()
	)


## Point where rounds fired now go into the ground, when they get that far.
func _update_impact(origin: Vector3, nose: Vector3) -> void:
	impact_point = Vector2.INF
	var weapon: WeaponDef = aircraft.primary_gun.weapon
	if not weapon.hits_ground or nose.y >= 0.0:
		return
	var path: float = origin.y / -nose.y
	if path <= weapon.range_m:
		impact_point = camera.unproject_position(origin + nose * path)


func _draw() -> void:
	if not is_active:
		return
	var t0: int = Time.get_ticks_usec()
	_batch.clear()
	var color: Color = _color()
	# Outline first, then the coloured lines on top of it.
	_add_shapes(Color(UiTheme.INK, 0.55), LINE + OUTLINE)
	_add_shapes(color, LINE)
	_batch.submit(self)
	var text: String = label_text()
	if text != "":
		var line: TextLine = _shaped(text)
		var at: Vector2 = reticle_point + Vector2(_label_left(line.get_size().x), LABEL_OFFSET)
		line.draw_outline(get_canvas_item(), at, 6, UiTheme.INK)
		line.draw(get_canvas_item(), at, color)
	_draw_usec += Time.get_ticks_usec() - t0


## The text stands under the reticle, or left of the ladder that comes with a label.
func _label_left(width: float) -> float:
	return -width - ARROW * 2.5 if has_label else -width * 0.5


func _color() -> Color:
	match sight.status:
		GunSight.Status.READY:
			return HudContacts.color(HudContacts.Kind.ENEMY)
		GunSight.Status.NO_TARGET:
			return Color(UiTheme.TEXT, 0.6)
	return HudContacts.color(HudContacts.Kind.OBJECTIVE)


func _add_shapes(color: Color, width: float) -> void:
	_batch.add_ring(reticle_point, RING_RADIUS, width, SEGMENTS, color)
	_batch.add_ring(reticle_point, EYE_RADIUS, width * 0.7, 14, color)
	for side: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		_batch.add_polyline(
			PackedVector2Array([reticle_point + side * RING_RADIUS, reticle_point + side * (RING_RADIUS + TICK)]),
			width,
			color
		)
	_add_lock(color, width)
	if impact_point.is_finite():
		for diagonal: Vector2 in [Vector2(1.0, 1.0), Vector2(1.0, -1.0)]:
			var arm: Vector2 = diagonal * PIPPER_RADIUS
			_batch.add_polyline(PackedVector2Array([impact_point - arm, impact_point + arm]), width, color)
	if sight.status == GunSight.Status.NO_TARGET:
		return
	if sight.status == GunSight.Status.READY:
		_batch.add_ring(reticle_point, READY_RADIUS, width, SEGMENTS, color)
	_add_pipper(color, width)
	if sight.status == GunSight.Status.CLIMB:
		_add_arrow(Vector2.UP, color, width)
	elif sight.status == GunSight.Status.DIVE:
		_add_arrow(Vector2.DOWN, color, width)


func _add_pipper(color: Color, width: float) -> void:
	var p: Vector2 = pipper_point
	var r: float = PIPPER_RADIUS
	(
		_batch
		. add_polyline(
			PackedVector2Array(
				[
					p + Vector2.UP * r,
					p + Vector2.RIGHT * r,
					p + Vector2.DOWN * r,
					p + Vector2.LEFT * r,
					p + Vector2.UP * r,
				]
			),
			width,
			color
		)
	)
	var gap: Vector2 = p - reticle_point
	if gap.length() > RING_RADIUS + r:
		var along: Vector2 = gap.normalized()
		_batch.add_polyline(
			PackedVector2Array([reticle_point + along * RING_RADIUS, p - along * r]), width * 0.6, Color(color, 0.7)
		)


## Filled triangle beside the label: climb or dive.
func _add_arrow(up_or_down: Vector2, color: Color, width: float) -> void:
	var size_px: float = ARROW + (width - LINE)
	var at: Vector2 = (
		reticle_point + Vector2(_label_left(_shaped(label_text()).get_size().x) - ARROW * 2.0, LABEL_OFFSET + 14.0)
	)
	(
		_batch
		. add_polygon(
			PackedVector2Array(
				[
					at + up_or_down * size_px,
					at - up_or_down * size_px + Vector2.RIGHT * size_px,
					at - up_or_down * size_px + Vector2.LEFT * size_px,
				]
			),
			color
		)
	)


func _add_lock(color: Color, width: float) -> void:
	var launcher: MissileLauncher = aircraft.missile_launcher
	if launcher == null or launcher.tracker.candidate == null:
		return
	if launcher.tracker.is_locked:
		var box: Rect2 = Rect2(reticle_point - Vector2.ONE * LOCK_RADIUS, Vector2.ONE * LOCK_RADIUS * 2.0)
		_batch.add_rect_outline(box.grow((width - LINE) * 0.5), width, color)
		return
	var ratio: float = launcher.tracker.progress_ratio()
	var arc: PackedVector2Array = PackedVector2Array()
	var steps: int = maxi(ceili(SEGMENTS * ratio), 1)
	for i: int in steps + 1:
		arc.append(reticle_point + Vector2.UP.rotated(TAU * ratio * i / steps) * LOCK_RADIUS)
	_batch.add_polyline(arc, width, color)


## Shaped text, reused across frames: the quantised distances repeat.
func _shaped(text: String) -> TextLine:
	var line: TextLine = _labels.get(text, null)
	if line == null:
		if _labels.size() >= LABEL_CACHE_MAX:
			_labels.clear()
		line = TextLine.new()
		line.add_string(text, get_theme_default_font(), LABEL_SIZE)
		_labels[text] = line
	return line
