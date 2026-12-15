# SPDX-License-Identifier: GPL-2.0-only
## Heading-up radar (M3-06, UI-HUD-RADAR): player at the centre pointing up, living units within
## `range_m` as dots (red enemy, blue ally; aircraft round, ground units square), active objective
## markers as yellow diamonds clamped to the rim; the unit painted by the player's Mark gets a ring.
## `range_m` comes from the player's AircraftDef.radar_range (M4-01). Redrawn at REFRESH_HZ.
class_name RadarView
extends Control

const REFRESH_HZ: float = 10.0
const RIM: Color = Color(0.85, 0.92, 1.0, 0.6)
const BACKGROUND: Color = Color(0.03, 0.06, 0.1, 0.32)

@export var range_m: float = 1500.0

var contacts: HudContacts
var redraws: int = 0
var compact_mode: bool = false

var _since: float = 0.0

var _draw_usec: int = 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_since += delta
	if _since >= 1.0 / REFRESH_HZ:
		_since = 0.0
		queue_redraw()


## Radar-space offset (pixels from the centre, y down) of `point` seen from `origin` with the
## player's `heading` (degrees, 0 = -Z) pointing up; clamped to `radius`.
static func to_radar(origin: Vector2, heading: float, point: Vector2, p_range: float, radius: float) -> Vector2:
	var rel: Vector2 = (point - origin) / p_range * radius
	# World -Z is "up" at heading 0; rotate so the flight direction points up.
	var out: Vector2 = rel.rotated(-deg_to_rad(heading))
	return out.limit_length(radius)


## Triangle pointing at `heading_delta` clockwise from the radar's up direction.
static func direction_arrow(center: Vector2, heading_delta: float, length: float) -> PackedVector2Array:
	var forward: Vector2 = Vector2.UP.rotated(deg_to_rad(heading_delta))
	var side: Vector2 = forward.orthogonal()
	return PackedVector2Array(
		[
			center + forward * length,
			center - forward * length * 0.7 + side * length * 0.65,
			center - forward * length * 0.7 - side * length * 0.65,
		]
	)


## CPU time spent in `_draw` since the last call (HUD budget accounting).
func take_draw_usec() -> int:
	var spent: int = _draw_usec
	_draw_usec = 0
	return spent


func _draw() -> void:
	var t0: int = Time.get_ticks_usec()
	_draw_content()
	_draw_usec += Time.get_ticks_usec() - t0


func _draw_content() -> void:
	redraws += 1
	var radius: float = minf(size.x, size.y) * 0.5
	var centre: Vector2 = size * 0.5
	draw_circle(centre, radius, BACKGROUND)
	draw_arc(centre, radius, 0.0, TAU, 48, RIM, 2.0)
	if not compact_mode:
		draw_arc(centre, radius * 0.5, 0.0, TAU, 32, Color(RIM, 0.25), 1.0)
	if contacts == null or contacts.player == null:
		return
	var origin: Vector2 = contacts.player_ground()
	var heading: float = contacts.player.flight.heading
	for unit: Node3D in contacts.units:
		if not HudContacts.unit_alive(unit):
			continue
		var pos: Vector3 = HudContacts.unit_position(unit)
		var ground: Vector2 = Vector2(pos.x, pos.z)
		if origin.distance_to(ground) > range_m:
			continue
		var at: Vector2 = centre + to_radar(origin, heading, ground, range_m, radius)
		var color: Color = HudContacts.COLORS[contacts.kind_of(unit)]
		var aircraft: Aircraft = unit as Aircraft
		if aircraft != null:
			_draw_direction_arrow(at, aircraft.flight.heading - heading, radius * 0.075, color)
		else:
			draw_rect(Rect2(at - Vector2(3.5, 3.5), Vector2(7.0, 7.0)), color)
		if contacts.is_marked(unit):
			draw_arc(at, 8.0, 0.0, TAU, 16, HudContacts.COLORS[HudContacts.Kind.OBJECTIVE], 2.0)
	for marker_id: StringName in contacts.objective_points:
		var at: Vector2 = centre + to_radar(origin, heading, contacts.objective_points[marker_id], range_m, radius)
		var d: float = 6.0
		var diamond: PackedVector2Array = [
			at + Vector2(0, -d), at + Vector2(d, 0), at + Vector2(0, d), at + Vector2(-d, 0)
		]
		draw_colored_polygon(diamond, HudContacts.COLORS[HudContacts.Kind.OBJECTIVE])
	# Keep the flight direction visible at the shared joystick center.
	_draw_direction_arrow(centre, 0.0, radius * 0.1, Color.WHITE)


func _draw_direction_arrow(center: Vector2, heading_delta: float, length: float, color: Color) -> void:
	var points: PackedVector2Array = direction_arrow(center, heading_delta, length)
	draw_colored_polygon(points, color)
	var outline: PackedVector2Array = points.duplicate()
	outline.append(points[0])
	draw_polyline(outline, Color(0.02, 0.04, 0.07, 0.95), maxf(1.5, length * 0.12), true)
