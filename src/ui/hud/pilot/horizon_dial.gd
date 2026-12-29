# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Artificial horizon at the left edge of a computer screen (M8-41, after the owner's picture): the ball shows pitch
## and roll of the aircraft behind a fixed aircraft symbol. Bezel, ball and symbol are drawn once; in flight the ball
## is only moved and turned, so it costs no drawing.
class_name HorizonDial
extends Control

const SIDE: float = 256.0
const RADIUS: float = 124.0
const WINDOW: float = 91.0
## Units on the ball per degree of pitch.
const PER_DEGREE: float = 2.7
const LADDER_STEP: int = 5
const LADDER_END: int = 80
const FONT_SIZE: int = 17
const NAME_SIZE: int = 20
const BALL_REACH: float = 480.0
const SKY: Color = Color(0.3, 0.57, 0.68)
const SKY_FAR: Color = Color(0.16, 0.38, 0.52)
const EARTH: Color = Color(0.4, 0.36, 0.17)
const EARTH_FAR: Color = Color(0.25, 0.22, 0.11)
const RED: Color = Color(0.93, 0.27, 0.2)
const GLASS: Color = Color(0.09, 0.14, 0.18, 0.86)
const BANK_TICKS: PackedInt32Array = [-150, -120, -60, -45, -30, -20, -10, 10, 20, 30, 45, 60, 120, 150]
const MASK_SHADER: String = "res://src/ui/hud/pilot/dial_mask.gdshader"

var aircraft: Aircraft
## Shown attitude in degrees: pitch -90..90, positive = nose up; roll positive = right wing down.
var pitch: float = 0.0
var roll: float = 0.0

var _ball: Control
var _symbol: Control
var _mask: ShaderMaterial
var _texts: TextCache


func _init() -> void:
	name = "Horizon"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2.ONE * SIDE


func _ready() -> void:
	_texts = TextCache.new(get_theme_font(&"font", UiFlightTheme.VALUE))
	_mask = ShaderMaterial.new()
	_mask.shader = load(MASK_SHADER)
	_mask.set_shader_parameter(&"radius", WINDOW)
	_ball = _layer(_draw_ball)
	_ball.material = _mask
	_symbol = _layer(_draw_symbol)
	_turn_ball()


## Attitude that a gyro shows for a flight path at `path_pitch` degrees (beyond 90 = on the back, in a loop) and
## `path_roll` degrees: x = pitch, y = roll.
static func attitude_of(path_pitch: float, path_roll: float) -> Vector2:
	var nose: float = wrapf(path_pitch, -180.0, 180.0)
	if absf(nose) <= 90.0:
		return Vector2(nose, wrapf(path_roll, -180.0, 180.0))
	return Vector2(signf(nose) * 180.0 - nose, wrapf(path_roll + 180.0, -180.0, 180.0))


func _process(_delta: float) -> void:
	if aircraft != null:
		refresh()


func refresh() -> void:
	var flight: FlightModel = aircraft.flight
	var shown: Vector2 = attitude_of(flight.pitch, flight.bank)
	if is_equal_approx(shown.x, pitch) and is_equal_approx(shown.y, roll):
		return
	pitch = shown.x
	roll = shown.y
	_turn_ball()


## Nose up moves the horizon down, right wing down turns it to the left.
func _turn_ball() -> void:
	if _ball == null:
		return
	var middle: Vector2 = Vector2.ONE * SIDE * 0.5
	_ball.rotation = -deg_to_rad(roll)
	_ball.position = middle + Vector2(0.0, pitch * PER_DEGREE).rotated(_ball.rotation)
	_mask.set_shader_parameter(&"centre", Vector2(0.0, -pitch * PER_DEGREE))


func _layer(draw_part: Callable) -> Control:
	var layer: Control = Control.new()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.draw.connect(draw_part)
	add_child(layer)
	return layer


func _draw() -> void:
	var batch: TriangleBatch = TriangleBatch.new()
	add_bezel(batch)
	var middle: Vector2 = Vector2.ONE * SIDE * 0.5
	for angle: int in BANK_TICKS:
		var side: Vector2 = Vector2.UP.rotated(deg_to_rad(angle))
		var from: float = RADIUS - (17.0 if absi(angle) % 30 == 0 else 12.0)
		batch.add_soft_line(middle + side * from, middle + side * (RADIUS - 5.0), 2.0, UiFlightTheme.WHITE)
	for i: int in 4:
		var side: Vector2 = Vector2.UP.rotated(i * PI * 0.5)
		var across: Vector2 = side.orthogonal() * 8.0
		var tip: Vector2 = middle + side * (WINDOW + 7.0)
		var foot: Vector2 = middle + side * (WINDOW + 23.0)
		batch.add_polygon(
			[tip, foot + across, foot - across], UiFlightTheme.CYAN if i % 2 == 1 else UiFlightTheme.WHITE
		)
	batch.submit(self)


## Round dark glass with a pale rim, the body of both dials.
static func add_bezel(batch: TriangleBatch) -> void:
	var middle: Vector2 = Vector2.ONE * SIDE * 0.5
	batch.add_soft_circle(middle, RADIUS, 96, GLASS)
	batch.add_soft_ring(middle, RADIUS, 2.5, 96, Color(UiFlightTheme.METAL, 0.8))


## Sky, earth and the pitch ladder; the origin lies on the horizon.
func _draw_ball() -> void:
	var batch: TriangleBatch = TriangleBatch.new()
	for up: bool in [true, false]:
		var end: float = -BALL_REACH if up else BALL_REACH
		var near: Color = SKY if up else EARTH
		var far: Color = SKY_FAR if up else EARTH_FAR
		var points: PackedVector2Array = [
			Vector2(-BALL_REACH, 0.0), Vector2(BALL_REACH, 0.0), Vector2(BALL_REACH, end), Vector2(-BALL_REACH, end)
		]
		batch.add_shaded_polygon(points, [near, near, far, far])
	batch.add_soft_line(Vector2(-BALL_REACH, 0.0), Vector2(BALL_REACH, 0.0), 2.0, UiFlightTheme.WHITE)
	for angle: int in range(LADDER_STEP, LADDER_END + 1, LADDER_STEP):
		var numbered: bool = angle % 10 == 0
		var half: float = 19.0 if numbered else 10.0
		for y: float in [-angle * PER_DEGREE, angle * PER_DEGREE]:
			batch.add_soft_line(Vector2(-half, y), Vector2(half, y), 2.0 if numbered else 1.5, UiFlightTheme.WHITE)
			if not numbered:
				continue
			var text: String = str(angle)
			var line: Vector2 = _texts.line(text, FONT_SIZE).get_size()
			_texts.add(text, FONT_SIZE, Vector2(-half - 6.0, y - line.y * 0.5), UiFlightTheme.WHITE, 1.0)
			_texts.add(text, FONT_SIZE, Vector2(half + 6.0, y - line.y * 0.5), UiFlightTheme.WHITE)
	batch.submit(_ball)
	_texts.flush(_ball)


## What stands still in front of the ball: roll mark, aircraft symbol, name of the instrument.
func _draw_symbol() -> void:
	var batch: TriangleBatch = TriangleBatch.new()
	var middle: Vector2 = Vector2.ONE * SIDE * 0.5
	var top: Vector2 = middle - Vector2(0.0, WINDOW - 2.0)
	batch.add_polygon([top, top + Vector2(9.0, 15.0), top + Vector2(-9.0, 15.0)], RED)
	var wings: PackedVector2Array = [middle + Vector2(-54, 0), middle + Vector2(-22, 0), middle + Vector2(-14, 9)]
	wings.append_array(
		[middle + Vector2(0, 14), middle + Vector2(14, 9), middle + Vector2(22, 0), middle + Vector2(54, 0)]
	)
	batch.add_soft_polyline(wings, 7.0, Color(UiFlightTheme.DARK, 0.85))
	batch.add_soft_polyline(wings, 3.5, UiFlightTheme.WHITE)
	batch.add_soft_circle(middle, 6.0, 24, Color(UiFlightTheme.DARK, 0.85))
	batch.add_soft_circle(middle, 3.5, 24, UiFlightTheme.WHITE)
	var plate: Vector2 = middle + Vector2(0.0, WINDOW - 14.0)
	var title: String = tr("HUD_HORIZON_MARK")
	var extent: Vector2 = _texts.line(title, NAME_SIZE).get_size()
	var tag: Rect2 = Rect2(plate - extent * 0.5, extent).grow_individual(5.0, -2.0, 5.0, -2.0)
	batch.add_rect(tag, Color(UiFlightTheme.DARK, 0.85))
	batch.add_soft_ring(middle, WINDOW, 3.0, 96, Color(UiFlightTheme.DARK, 0.9))
	batch.submit(_symbol)
	_texts.draw(_symbol, title, NAME_SIZE, plate - Vector2(0.0, extent.y * 0.5), RED, 0.5)
