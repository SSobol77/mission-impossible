# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Heading-up radar (M3-06, UI-HUD-RADAR): player at the centre pointing up, living units within
## `range_m` as dots (red enemy, blue ally; aircraft round, ground units square), active objective
## markers as diamonds clamped to the rim (yellow, red = destroy) and places to photograph as blue
## cameras; the unit painted by the player's Mark gets a ring.
## `range_m` comes from the player's AircraftDef.radar_range (M4-01). Redrawn at REFRESH_HZ.
## Bad weather (M7-02) hides contacts beyond `range_m × WeatherState.radar_factor()` (a ring shows it).
## Drones (M4-11): a hostile jammer covering the player fills the scope with noise and hides
## contacts beyond half the reach; ground units within an allied recon drone's reveal radius show
## at any distance (clamped to the rim).
class_name RadarView
extends Control

const REFRESH_HZ: float = 10.0
const RIM: Color = Color(0.85, 0.92, 1.0, 0.6)
const BACKGROUND: Color = Color(0.03, 0.06, 0.1, 0.32)
const OUTLINE: Color = Color(0.02, 0.04, 0.07, 0.95)
const NOISE: Color = Color(0.85, 0.92, 1.0, 0.45)
## Noise specks drawn per redraw while jammed.
const NOISE_SPECKS: int = 28

@export var range_m: float = 1500.0

var contacts: HudContacts
var redraws: int = 0
var compact_mode: bool = false

var _since: float = 0.0

var _draw_usec: int = 0
var _batch: TriangleBatch = TriangleBatch.new()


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
## Upward triangle centred on `at` (enemy ground units in colour-blind mode).
static func enemy_triangle(at: Vector2, half: float) -> PackedVector2Array:
	return [at + Vector2(0.0, -half * 1.2), at + Vector2(half, half * 0.8), at + Vector2(-half, half * 0.8)]


func take_draw_usec() -> int:
	var spent: int = _draw_usec
	_draw_usec = 0
	return spent


func _draw() -> void:
	var t0: int = Time.get_ticks_usec()
	_draw_content()
	_draw_usec += Time.get_ticks_usec() - t0


## Draws everything as one triangle batch (M6-06): one draw call instead of ~2 per contact
## (polygon and wide-line commands each cost a draw call; the radar alone cost 44 in the benchmark).
func _draw_content() -> void:
	redraws += 1
	var radius: float = _radius()
	var centre: Vector2 = size * 0.5
	_batch.clear()
	_draw_ground(centre, radius)
	_add_background(centre, radius)
	if contacts != null and contacts.player != null:
		var origin: Vector2 = contacts.player_ground()
		var heading: float = _up_heading()
		# Weather (M7-02) shortens what the radar sees; the scale stays, a ring marks the reach.
		var reach: float = range_m * WeatherState.radar_factor()
		if reach < range_m:
			_batch.add_ring(centre, radius * reach / range_m, 1.5, 40, Color(RIM, 0.6))
		var targets: Array[CombatTarget] = []
		if contacts.player.projectile_pool != null:
			targets = contacts.player.projectile_pool.targets()
		var team: Team.Faction = contacts.player.definition.team
		var jammed: bool = DroneEffects.is_jammed(origin, team, targets)
		if jammed:
			reach *= 0.5
			_add_noise(centre, radius)
		for unit: Node3D in contacts.units:
			if not HudContacts.unit_alive(unit):
				continue
			var pos: Vector3 = HudContacts.unit_position(unit)
			var ground: Vector2 = Vector2(pos.x, pos.z)
			# What the mission asks to destroy always shows, at the rim when it is far away (M8-38).
			var wanted: bool = contacts.objective_units.has(unit)
			if origin.distance_to(ground) > reach and not wanted:
				var revealed: bool = not unit is Aircraft and DroneEffects.revealed_by_recon(ground, team, targets)
				if not revealed:
					continue
			var at: Vector2 = centre + to_radar(origin, heading, ground, range_m, radius)
			var kind: HudContacts.Kind = contacts.kind_of(unit)
			var color: Color = HudContacts.color(kind)
			# Colour-blind mode (M7-09) adds shapes: enemy ground units are triangles, enemy aircraft
			# carry a ring, so friend and foe differ without colour.
			var shapes: bool = Accessibility.shapes_enabled() and kind == HudContacts.Kind.ENEMY
			var aircraft: Aircraft = unit as Aircraft
			if kind == HudContacts.Kind.ENEMY and aircraft == null:
				_add_glow(at, color)
			if aircraft != null:
				_add_arrow(at, aircraft.flight.heading - heading, radius * 0.075, color)
				if shapes:
					_batch.add_ring(at, radius * 0.1, 1.5, 12, color)
			elif shapes:
				_batch.add_polygon(enemy_triangle(at, 5.0), color)
			else:
				_batch.add_rect(Rect2(at - Vector2(3.5, 3.5), Vector2(7.0, 7.0)), color)
			if wanted:
				_batch.add_ring(at, 10.0, 3.0, 16, color)
			if contacts.is_marked(unit):
				_batch.add_ring(at, 8.0, 2.0, 16, HudContacts.color(HudContacts.Kind.OBJECTIVE))
		for marker_id: StringName in contacts.objective_points:
			var point: Vector2 = contacts.objective_points[marker_id]
			var at: Vector2 = centre + to_radar(origin, heading, point, range_m, radius)
			var kind: HudContacts.Kind = contacts.point_kind(marker_id)
			if kind == HudContacts.Kind.PHOTO:
				PhotoMark.add(_batch, at, 9.0, HudContacts.color(kind))
				continue
			var d: float = 6.0
			var diamond: PackedVector2Array = [
				at + Vector2(0, -d), at + Vector2(d, 0), at + Vector2(0, d), at + Vector2(-d, 0)
			]
			_batch.add_polygon(diamond, HudContacts.color(kind))
		_add_player(centre, radius)
	_batch.submit(self)


## Radius of the dial, heading that points up, and the parts that `MapScope` replaces.
func _radius() -> float:
	return minf(size.x, size.y) * 0.5


func _up_heading() -> float:
	return contacts.player.flight.heading


func _draw_ground(_centre: Vector2, _dial_radius: float) -> void:
	pass


## Inside the flight stick (compact) the glass and the rings belong to the stick.
func _add_background(centre: Vector2, radius: float) -> void:
	if compact_mode:
		return
	_batch.add_circle(centre, radius, 48, BACKGROUND)
	_batch.add_ring(centre, radius, 2.0, 48, RIM)
	_batch.add_ring(centre, radius * 0.5, 1.0, 32, Color(RIM, 0.25))


func _add_glow(_at: Vector2, _color: Color) -> void:
	pass


## Keeps the flight direction visible at the shared joystick centre.
func _add_player(centre: Vector2, radius: float) -> void:
	if compact_mode:
		_add_own_arrow(centre, radius)
	else:
		_add_arrow(centre, 0.0, radius * 0.1, Color.WHITE)


## Jammer noise (M4-11): specks at pseudo-random spots that change every redraw (hash of the redraw
## count; presentation only, no gameplay RNG stream).
func _add_noise(centre: Vector2, radius: float) -> void:
	for i: int in NOISE_SPECKS:
		var h: int = hash(redraws * 131 + i * 7919)
		var angle: float = float(h & 0xFFFF) / 65535.0 * TAU
		var dist: float = sqrt(float((h >> 16) & 0xFFFF) / 65535.0) * radius * 0.95
		var at: Vector2 = centre + Vector2.from_angle(angle) * dist
		_batch.add_rect(Rect2(at - Vector2(1.5, 1.5), Vector2(3.0, 3.0)), NOISE)


## The player in the middle of the stick: a wide arrow, lighter on its left half.
func _add_own_arrow(centre: Vector2, radius: float) -> void:
	var tip: Vector2 = centre - Vector2(0.0, radius * 0.105)
	var foot: Vector2 = centre + Vector2(0.0, radius * 0.08)
	var half: Vector2 = Vector2(radius * 0.09, 0.0)
	_batch.add_polyline(PackedVector2Array([tip, foot + half, foot - half, tip]), radius * 0.03, Color(OUTLINE, 0.5))
	_batch.add_polygon(PackedVector2Array([tip, foot, foot - half]), Color.WHITE)
	_batch.add_polygon(PackedVector2Array([tip, foot + half, foot]), Color(0.78, 0.9, 0.97))


## Filled heading arrow with a dark outline.
func _add_arrow(center: Vector2, heading_delta: float, length: float, color: Color) -> void:
	var points: PackedVector2Array = direction_arrow(center, heading_delta, length)
	_batch.add_polygon(points, color)
	var outline: PackedVector2Array = points.duplicate()
	outline.append(points[0])
	_batch.add_polyline(outline, maxf(1.5, length * 0.12), OUTLINE)
