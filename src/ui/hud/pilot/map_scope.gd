# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Round map of the view behind the aircraft (M8-21): the radar drawn over a photograph of the real terrain
## (`MapPhoto`), north up, with the letters of the compass, the player's direction and the cone the camera sees.
## Contacts follow the same rules as on the radar of the flight stick.
class_name MapScope
extends RadarView

const RADIUS: float = 181.0
## Room around the rim for the letters, and the size of the rim picture.
const MARGIN: float = 32.0
const RIM_SIDE: float = 376.0
const LETTER_SIZE: int = 24
const CIRCLE_STEPS: int = 64
const CONE_STEPS: int = 12
const PHOTO_TINT: Color = Color(0.78, 0.88, 0.84, 0.95)
## Dark glass over the photograph: calms the fields, so the contacts stay readable.
const PHOTO_GLASS: Color = Color(0.1, 0.19, 0.19, 0.42)
const GROUND: Color = Color(0.15, 0.24, 0.2, 0.86)

## Photograph of the ground, north up, and the ground rectangle (x, z) it shows; null = plain glass.
var photo: Texture2D
var photo_area: Rect2 = Rect2()
var camera: Camera3D

var _rim: Texture2D
var _texts: TextCache


func _init() -> void:
	name = "Map"
	custom_minimum_size = Vector2.ONE * (RADIUS + MARGIN) * 2.0


func _ready() -> void:
	super()
	_rim = UiFlightTheme.picture("map_rim")
	_texts = TextCache.new(get_theme_font(&"font", UiFlightTheme.VALUE))


## Angle that the camera sees from side to side, degrees.
static func view_angle(p_camera: Camera3D, view: Vector2) -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(p_camera.fov) * 0.5) * view.x / maxf(view.y, 1.0)))


func _radius() -> float:
	return minf(size.x, size.y) * 0.5 - MARGIN


func _up_heading() -> float:
	return 0.0


func _draw_ground(centre: Vector2, radius: float) -> void:
	var points: PackedVector2Array = []
	var uvs: PackedVector2Array = []
	var origin: Vector2 = contacts.player_ground() if contacts != null and contacts.player != null else Vector2.ZERO
	for i: int in CIRCLE_STEPS:
		var side: Vector2 = Vector2.from_angle(TAU * i / CIRCLE_STEPS)
		points.append(centre + side * radius)
		if photo != null:
			uvs.append((origin + side * range_m - photo_area.position) / photo_area.size)
	if photo != null:
		draw_colored_polygon(points, PHOTO_TINT, uvs, photo)
		draw_colored_polygon(points, PHOTO_GLASS)
	else:
		draw_colored_polygon(points, GROUND)
	var rim: Vector2 = Vector2.ONE * RIM_SIDE * radius / RADIUS
	draw_texture_rect(_rim, Rect2(centre - rim * 0.5, rim), false)
	for i: int in 4:
		var side: Vector2 = Vector2.UP.rotated(i * PI * 0.5)
		var text: String = tr(CompassBand.LETTERS[i * 2])
		var line: Vector2 = _texts.line(text, LETTER_SIZE).get_size()
		var at: Vector2 = centre + side * (radius + 15.0) - Vector2(0.0, line.y * 0.5)
		_texts.add(text, LETTER_SIZE, at, UiFlightTheme.WHITE, 0.5)
	_texts.flush(self)


func _add_background(centre: Vector2, radius: float) -> void:
	if camera == null or contacts == null or contacts.player == null:
		return
	var half: float = deg_to_rad(view_angle(camera, get_viewport_rect().size)) * 0.5
	var ahead: Vector2 = Vector2.UP.rotated(deg_to_rad(contacts.player.flight.heading))
	var base: int = _batch.points.size()
	_batch.points.append(centre)
	_batch.colors.append(Color(UiFlightTheme.CYAN, 0.5))
	for i: int in CONE_STEPS + 1:
		var side: Vector2 = ahead.rotated(lerpf(-half, half, float(i) / CONE_STEPS))
		_batch.points.append(centre + side * radius)
		_batch.colors.append(Color(UiFlightTheme.CYAN, 0.16))
		if i > 0:
			_batch.indices.append_array([base, base + i, base + i + 1])
	for side: float in [-half, half]:
		var edge: Vector2 = centre + ahead.rotated(side) * radius
		_batch.add_polyline([centre, edge], 1.5, Color(UiFlightTheme.CYAN, 0.5))


func _add_glow(at: Vector2, color: Color) -> void:
	_batch.add_circle(at, 10.0, 12, Color(color, 0.35))


func _add_player(centre: Vector2, _dial_radius: float) -> void:
	var ahead: Vector2 = Vector2.UP.rotated(deg_to_rad(contacts.player.flight.heading))
	var side: Vector2 = ahead.orthogonal()
	var tip: Vector2 = centre + ahead * 20.0
	var left: Vector2 = centre - ahead * 14.0 + side * 13.0
	var right: Vector2 = centre - ahead * 14.0 - side * 13.0
	var notch: Vector2 = centre - ahead * 7.0
	_batch.add_polyline([tip, left, notch, right, tip], 5.0, OUTLINE)
	_batch.add_polygon([tip, left, notch], Color(0.86, 0.97, 1.0))
	_batch.add_polygon([tip, notch, right], Color(0.66, 0.86, 0.94))
