# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Drawing of the bomb sight in the slim version (M8-110), like the computed impact point of a head-up display: a
## pipper where a bomb released now lands, the blast lying on the ground in perspective, the line of the coming impact
## points with a mark for every second of flight, and the time of fall and distance as numbers. All lines have a dark
## edge, so that they stay readable over snow, water and forest. When the point lies below the picture, an arrow at the
## lower edge says so and the numbers stay.
class_name BombReticle
extends RefCounted

const RING: float = 19.0
const ARM: float = 11.0
const DOT: float = 2.6
const LINE: float = 2.2
const EDGE: float = 2.4
## Openings of the ring, degrees to each side of an arm.
const GAP_DEG: float = 16.0
## Points of the blast on the ground; every fourth stretch of it is open.
const BLAST_POINTS: int = 48
const DASH: int = 4
## Seconds of flight that the line of the coming impact points reaches ahead.
const TRACK_S: int = 3
const TRACK_MARK: float = 9.0
const TEXT_SIZE: int = 19
const TEXT_GAP: float = 16.0
## Free room at the lower edge of the picture for the arrow.
const FOOT: float = 46.0

var _batch: TriangleBatch = TriangleBatch.new()
var _texts: TextCache
## The pipper around the origin in the colour it was last drawn with: its shape never changes.
var _pipper: TriangleBatch = TriangleBatch.new()
var _pipper_ink: Color = Color.TRANSPARENT


func _init(font: Font) -> void:
	_texts = TextCache.new(font)


## Draws the sight of `aircraft` for a bomb that lands at `impact` on `item`; `strength` = opacity of the lines.
func draw(item: Control, camera: Camera3D, aircraft: Aircraft, impact: Vector2, color: Color, strength: float) -> void:
	var bay: BombBay = aircraft.bomb_bay
	var hills: TerrainFloorDef = aircraft.relief()
	var view: Rect2 = item.get_viewport_rect()
	var world: Vector3 = on_ground(impact, hills)
	var is_ahead: bool = not camera.is_position_behind(world)
	var point: Vector2 = camera.unproject_position(world) if is_ahead else Vector2(view.size.x * 0.5, INF)
	var shade: Color = Color(UiFlightTheme.DARK, 0.75 * strength)
	var ink: Color = Color(color, strength)
	_batch.clear()
	var numbers: Vector2 = point
	if point.y > view.end.y - FOOT or not view.has_point(point):
		point = Vector2(clampf(point.x, FOOT, view.end.x - FOOT), clampf(point.y, FOOT, view.end.y - FOOT))
		for pass_width: float in [LINE + EDGE * 2.0, LINE]:
			_add_arrow(point, pass_width, shade if pass_width > LINE else ink)
		numbers = point + Vector2(RING, 0.0)
	else:
		var blast: Array[PackedVector2Array] = _blast(camera, impact, bay.weapon.blast_radius_m, hills)
		var track: Array[PackedVector2Array] = _track(camera, aircraft, impact, hills)
		for pass_width: float in [LINE + EDGE * 2.0, LINE]:
			var tint: Color = shade if pass_width > LINE else ink
			for stretch: PackedVector2Array in blast:
				_batch.add_soft_polyline(stretch, pass_width, tint)
			for stretch: PackedVector2Array in track:
				_batch.add_soft_polyline(stretch, pass_width - 0.4, tint)
		if ink != _pipper_ink:
			_pipper_ink = ink
			_form_pipper(shade, ink)
		_batch.add_shape(_pipper, point)
		numbers.x = point.x + RING + ARM
	_batch.submit(item)
	var metres: float = Vector2(aircraft.flight.position.x, aircraft.flight.position.z).distance_to(impact)
	var seconds: float = bay.fall_seconds(aircraft.muzzle_now(), aircraft.flight.position.y)
	var lines: PackedStringArray = [
		TranslationServer.translate("HUD_FALL_TIME") % seconds,
		TranslationServer.translate("HUD_HEIGHT") % roundi(metres)
	]
	for i: int in lines.size():
		var tall: float = _texts.line(lines[i], TEXT_SIZE).get_size().y
		_texts.add(lines[i], TEXT_SIZE, numbers + Vector2(TEXT_GAP, (i - 1) * tall), ink)
	_texts.flush(item)


static func on_ground(at: Vector2, hills: TerrainFloorDef) -> Vector3:
	return Vector3(at.x, hills.height_at(at.x, at.y) if hills != null else 0.0, at.y)


func _form_pipper(shade: Color, ink: Color) -> void:
	_pipper.clear()
	_add_ring(LINE + EDGE * 2.0, shade)
	_add_ring(LINE, ink)
	_pipper.add_soft_circle(Vector2.ZERO, DOT + 1.8, 20, shade)
	_pipper.add_soft_circle(Vector2.ZERO, DOT, 20, ink)


## Ring open at the four arms that reach out of it.
func _add_ring(width: float, color: Color) -> void:
	for quarter: int in 4:
		var arm: Vector2 = Vector2.UP.rotated(quarter * PI * 0.5)
		_pipper.add_soft_line(arm * (RING - 4.0), arm * (RING + ARM), width, color)
		var arc: PackedVector2Array = []
		for i: int in 9:
			arc.append(arm.rotated(deg_to_rad(lerpf(GAP_DEG, 90.0 - GAP_DEG, i / 8.0))) * RING)
		_pipper.add_soft_polyline(arc, width, color)


## The point lies further down than the picture reaches.
func _add_arrow(at: Vector2, width: float, color: Color) -> void:
	for step: float in [-9.0, 3.0]:
		var wedge: PackedVector2Array = [at + Vector2(-15, step), at + Vector2(0, step + 13), at + Vector2(15, step)]
		_batch.add_soft_polyline(wedge, width, color)


## Edge of the blast as it lies on the ground, in dashes.
static func _blast(
	camera: Camera3D, impact: Vector2, radius: float, hills: TerrainFloorDef
) -> Array[PackedVector2Array]:
	var dashes: Array[PackedVector2Array] = []
	for first: int in range(0, BLAST_POINTS, DASH):
		var dash: PackedVector2Array = []
		for i: int in range(first, first + DASH):
			var side: Vector2 = Vector2.from_angle(TAU * i / BLAST_POINTS) * radius
			var place: Vector3 = on_ground(impact + side, hills)
			if camera.is_position_behind(place):
				continue
			dash.append(camera.unproject_position(place))
		if dash.size() == DASH:
			dashes.append(dash)
	return dashes


## Where the next bombs would land if the aircraft flew on like now: a line from the pipper ahead and a mark per second.
static func _track(
	camera: Camera3D, aircraft: Aircraft, impact: Vector2, hills: TerrainFloorDef
) -> Array[PackedVector2Array]:
	var parts: Array[PackedVector2Array] = []
	var velocity: Vector3 = aircraft.flight.velocity()
	var second: Vector2 = Vector2(velocity.x, velocity.z)
	var from: Vector2 = camera.unproject_position(on_ground(impact, hills))
	for i: int in range(1, TRACK_S + 1):
		var place: Vector3 = on_ground(impact + second * i, hills)
		if camera.is_position_behind(place):
			break
		var to: Vector2 = camera.unproject_position(place)
		var along: Vector2 = from.direction_to(to)
		var start: Vector2 = from + along * (RING + ARM + 4.0) if i == 1 else from
		if along.dot(to - start) > 0.0:
			parts.append(PackedVector2Array([start, to]))
			var across: Vector2 = along.orthogonal() * TRACK_MARK / float(i)
			parts.append(PackedVector2Array([to - across, to + across]))
		from = to
	return parts
