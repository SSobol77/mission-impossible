# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Altimeter below the artificial horizon (M8-41, after the owner's picture): one turn of the hand = 1000 m, the window
## shows the height rounded to 10 m like the status panel. With segment physics, where the engine has its own dial,
## the climb rate stands below the hub and the title above it (M8-110). The face and
## the hand are drawn once; the hand only turns.
class_name AltimeterDial
extends Control

const FULL_TURN_M: float = 1000.0
const NUMBER_SIZE: int = 20
const TITLE_SIZE: int = 17
const VALUE_SIZE: int = 20
const VALUE_BOX: Vector2 = Vector2(76.0, 27.0)
const VALUE_Y: float = 47.0
## Below the hub, where the hand seldom points: most flying is done under 300 m.
const TITLE_Y: float = 12.0
## Place of the title over the climb rate.
const HIGH_TITLE_Y: float = -54.0
const CLIMB_SIZE: int = 18
const HAND: float = 98.0
const TAIL: float = 24.0
const SHORT_TAIL: float = 8.0

var aircraft: Aircraft
## Shown height, m.
var height: float = 0.0
## The climb rate is shown here instead of beside the power of the engine.
var with_climb: bool = false:
	set(value):
		if value != with_climb:
			with_climb = value
			queue_redraw()
			if _hand != null:
				_hand.queue_redraw()

var _hand: Control
var _value: Control
var _text: String = ""
var _climb: String = ""
var _texts: TextCache


func _init() -> void:
	name = "Altimeter"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2.ONE * HorizonDial.SIDE


func _ready() -> void:
	_texts = TextCache.new(get_theme_font(&"font", UiFlightTheme.VALUE))
	_value = _layer(_draw_value)
	_hand = _layer(_draw_hand)
	_hand.position = Vector2.ONE * HorizonDial.SIDE * 0.5


## Angle of the hand clockwise from the top, radians.
static func hand_angle(metres: float) -> float:
	return fposmod(metres, FULL_TURN_M) / FULL_TURN_M * TAU


func value_text() -> String:
	return _text


## Climb rate in m/s, "" when the dial does not show it.
func climb_text() -> String:
	return _climb


func _process(_delta: float) -> void:
	if aircraft != null:
		refresh()


func refresh() -> void:
	height = aircraft.flight.position.y
	_hand.rotation = hand_angle(height)
	var text: String = tr("HUD_HEIGHT") % (roundi(height / 10.0) * 10)
	var climb: String = tr("HUD_CLIMB") % roundi(ClimbAid.shown(aircraft.flight)) if with_climb else ""
	if text != _text or climb != _climb:
		_text = text
		_climb = climb
		_value.queue_redraw()


func _layer(draw_part: Callable) -> Control:
	var layer: Control = Control.new()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.draw.connect(draw_part)
	add_child(layer)
	return layer


func _draw() -> void:
	var batch: TriangleBatch = TriangleBatch.new()
	HorizonDial.add_bezel(batch)
	var middle: Vector2 = Vector2.ONE * HorizonDial.SIDE * 0.5
	for i: int in 50:
		var side: Vector2 = Vector2.UP.rotated(TAU * i / 50.0)
		var numbered: bool = i % 5 == 0
		var from: float = HorizonDial.RADIUS - (17.0 if numbered else 11.0)
		var color: Color = Color(UiFlightTheme.WHITE, 1.0 if numbered else 0.7)
		batch.add_soft_line(
			middle + side * from, middle + side * (HorizonDial.RADIUS - 5.0), 2.5 if numbered else 1.5, color
		)
		if numbered:
			var text: String = str(i * 20)
			var line: Vector2 = _texts.line(text, NUMBER_SIZE).get_size()
			var at: Vector2 = middle + side * (HorizonDial.RADIUS - 34.0) - Vector2(0.0, line.y * 0.5)
			_texts.add(text, NUMBER_SIZE, at, UiFlightTheme.WHITE, 0.5)
	var title: String = tr("HUD_ALTITUDE")
	var font_size: int = TITLE_SIZE
	while font_size > 10 and _texts.line(title, font_size).get_size().x > 112.0:
		font_size -= 1
	batch.submit(self)
	_texts.add(
		title, font_size, middle + Vector2(0.0, HIGH_TITLE_Y if with_climb else TITLE_Y), UiFlightTheme.WHITE, 0.5
	)
	_texts.flush(self)


func _draw_value() -> void:
	var middle: Vector2 = Vector2.ONE * HorizonDial.SIDE * 0.5 + Vector2(0.0, VALUE_Y)
	var box: Rect2 = Rect2(middle - VALUE_BOX * 0.5, VALUE_BOX)
	var batch: TriangleBatch = TriangleBatch.new()
	batch.add_rect(box, Color(UiFlightTheme.DARK, 0.9))
	batch.add_rect_outline(box.grow(0.75), 1.5, Color(UiFlightTheme.CYAN, 0.7))
	batch.submit(_value)
	var line: Vector2 = _texts.line(_text, VALUE_SIZE).get_size()
	_texts.draw(_value, _text, VALUE_SIZE, middle - Vector2(0.0, line.y * 0.5), UiFlightTheme.WHITE, 0.5)
	if _climb != "":
		var font_size: int = CLIMB_SIZE
		while font_size > 10 and _texts.line(_climb, font_size).get_size().x > 128.0:
			font_size -= 1
		var at: Vector2 = Vector2.ONE * HorizonDial.SIDE * 0.5 + Vector2(0.0, TITLE_Y)
		_texts.draw(_value, _climb, font_size, at, UiFlightTheme.WHITE, 0.5)


func _draw_hand() -> void:
	# Nothing may cover the climb rate below the hub.
	add_hand(_hand, HAND, SHORT_TAIL if with_climb else TAIL)


## Draws the hand of a dial, `length` long with a tail of `tail_length`, on `item`. It points up; the hub is the origin.
static func add_hand(item: CanvasItem, length: float, tail_length: float = TAIL) -> void:
	var blade: PackedVector2Array = [
		Vector2(0, -length), Vector2(4.5, -length + 16), Vector2(3, 0), Vector2(-3, 0), Vector2(-4.5, -length + 16)
	]
	var tail: PackedVector2Array = [Vector2(3, 0), Vector2(5, tail_length), Vector2(-5, tail_length), Vector2(-3, 0)]
	var rim: PackedVector2Array = blade.slice(0, 2)
	rim.append_array(tail)
	rim.append(blade[4])
	var batch: TriangleBatch = TriangleBatch.new()
	batch.add_soft_polyline(rim, 4.0, Color(UiFlightTheme.DARK, 0.85), true)
	batch.add_polygon(blade, Color(0.86, 0.97, 1.0))
	batch.add_polygon(tail, Color(0.86, 0.97, 1.0))
	batch.add_soft_circle(Vector2.ZERO, 9.0, 24, UiFlightTheme.DARK)
	batch.add_soft_circle(Vector2.ZERO, 5.5, 24, UiFlightTheme.METAL)
	batch.submit(item)
