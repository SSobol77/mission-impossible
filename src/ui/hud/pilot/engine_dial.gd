# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Engine dial of the segment physics, third at the left edge below horizon and altimeter (M8-110, asked for by the
## owner): the hand and the arc show the power of the engine from 0 to 100 % as it follows the lever, the window the
## same number, the line above it the revolutions. The lamp and the line at the foot tell the state of the engine and
## its key; the keys that move the lever stand at the two ends of the scale. The face is drawn once, the hand only
## turns, and the rest is drawn again only when a shown value changes.
class_name EngineDial
extends Control

## Angle of the hand at no power, clockwise from the top; full power is the same angle on the other side.
const END_DEG: float = 135.0
const TICKS: int = 20
const NUMBER_SIZE: int = 20
const VALUE_SIZE: int = 20
const STATE_SIZE: int = 16
const VALUE_BOX: Vector2 = Vector2(76.0, 27.0)
const TURNS_Y: float = 25.0
const VALUE_Y: float = 51.0
const STATE_Y: float = 78.0
const LAMP_Y: float = 99.0
const LAMP_RADIUS: float = 6.0
## Radius of the arc of the power and width of it.
const ARC: Vector2 = Vector2(113.0, 9.0)
const HAND: float = 84.0
const CAP: float = 28.0
## Distance of the keys from the hub, in the direction of the ends of the scale.
const CAP_AWAY: float = 78.0
const RATE_HZ: float = 10.0
const RPM_STEP: float = 10.0
## Share of the way to a new power per step.
const EASE: float = 0.35

var aircraft: Aircraft
## Shown power, 0..1.
var power: float = 0.0
var turns_text: String = ""
var state_text: String = ""
## Names of the keys for less and more power; empty when the device in use has none.
var less_key: String = ""
var more_key: String = ""

var _lamp: Color = UiTheme.TEXT_DIM
var _hand: Control
var _values: Control
var _texts: TextCache
var _batch: TriangleBatch = TriangleBatch.new()
var _since: float = 1.0
var _draw_usec: int = 0


func _init() -> void:
	name = "EngineDial"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2.ONE * HorizonDial.SIDE


func _ready() -> void:
	_texts = TextCache.new(get_theme_font(&"font", UiFlightTheme.VALUE))
	_values = _layer(_draw_values)
	_hand = _layer(_draw_hand)
	_hand.position = Vector2.ONE * HorizonDial.SIDE * 0.5
	_hand.rotation = hand_angle(power)


## Engine of `flown`; null without segment physics.
static func plant_of(flown: Aircraft) -> PowerPlant:
	if flown == null or flown.flight == null or flown.flight.airframe == null:
		return null
	return flown.flight.airframe.power_plant()


## Angle of the hand clockwise from the top, radians.
static func hand_angle(share: float) -> float:
	return deg_to_rad(lerpf(-END_DEG, END_DEG, clampf(share, 0.0, 1.0)))


## Name of the state of the engine and the key that switches it.
static func state_of(plant: PowerPlant) -> String:
	var state: String = "HUD_ENGINE_ON"
	if not plant.is_running():
		state = "HUD_ENGINE_START" if plant.is_starting() else "HUD_ENGINE_OFF"
	var key: String = KeyNames.of(InputActions.ENGINE)
	var text: String = TranslationServer.translate(state)
	return text if key == "" else "%s  [%s]" % [text, key]


static func lamp_of(plant: PowerPlant) -> Color:
	if plant.is_running():
		return UiFlightTheme.CYAN
	return UiFlightTheme.GOLD if plant.is_starting() else UiTheme.DANGER


func power_text() -> String:
	return "%d %%" % roundi(power * 100.0)


func take_draw_usec() -> int:
	var spent: int = _draw_usec
	_draw_usec = 0
	return spent


func _process(delta: float) -> void:
	_since += delta
	if not is_visible_in_tree() or _since < 1.0 / RATE_HZ:
		return
	_since = 0.0
	refresh(EASE)


## Takes over the values of the aircraft; `share` of a new power per call (1 = at once).
func refresh(share: float = 1.0) -> void:
	var plant: PowerPlant = plant_of(aircraft)
	if plant == null:
		return
	var next: float = lerpf(power, plant.power, share)
	if absf(next - plant.power) < 0.004:
		next = plant.power
	var turns: String = tr("HUD_RPM") % roundi(snappedf(plant.rpm(), RPM_STEP))
	var state: String = state_of(plant)
	var less: String = KeyNames.of(InputActions.THRUST_LESS)
	var more: String = KeyNames.of(InputActions.THRUST_MORE)
	var is_same: bool = is_equal_approx(next, power) and turns == turns_text and state == state_text
	if is_same and less == less_key and more == more_key:
		return
	power = next
	turns_text = turns
	state_text = state
	less_key = less
	more_key = more
	_lamp = lamp_of(plant)
	if _hand != null:
		_hand.rotation = hand_angle(power)
		_values.queue_redraw()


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
	batch.add_soft_polyline(_arc(1.0), ARC.y, Color(UiTheme.INK, 0.6))
	for i: int in TICKS + 1:
		var side: Vector2 = Vector2.UP.rotated(hand_angle(float(i) / TICKS))
		var numbered: bool = i % 4 == 0
		var from: float = HorizonDial.RADIUS - (24.0 if numbered else 20.0)
		var color: Color = Color(UiFlightTheme.WHITE, 1.0 if numbered else 0.7)
		batch.add_soft_line(middle + side * from, middle + side * (ARC.x + 5.0), 2.5 if numbered else 1.5, color)
		# The ends of the scale carry the keys.
		if numbered and i > 0 and i < TICKS:
			var text: String = str(i * 5)
			var line: Vector2 = _texts.line(text, NUMBER_SIZE).get_size()
			var at: Vector2 = middle + side * (HorizonDial.RADIUS - 41.0) - Vector2(0.0, line.y * 0.5)
			_texts.add(text, NUMBER_SIZE, at, UiFlightTheme.WHITE, 0.5)
	batch.submit(self)
	_texts.flush(self)


func _draw_values() -> void:
	var t0: int = Time.get_ticks_usec()
	var middle: Vector2 = Vector2.ONE * HorizonDial.SIDE * 0.5
	_batch.clear()
	if power > 0.004:
		_batch.add_soft_polyline(_arc(power), ARC.y - 3.0, UiFlightTheme.CYAN)
	var box: Rect2 = Rect2(middle + Vector2(0.0, VALUE_Y) - VALUE_BOX * 0.5, VALUE_BOX)
	_batch.add_rect(box, Color(UiFlightTheme.DARK, 0.9))
	_batch.add_rect_outline(box.grow(0.75), 1.5, Color(UiFlightTheme.CYAN, 0.7))
	var lamp: Vector2 = middle + Vector2(0.0, LAMP_Y)
	_batch.add_soft_circle(lamp, LAMP_RADIUS + 2.5, 24, Color(UiFlightTheme.DARK, 0.9))
	_batch.add_soft_circle(lamp, LAMP_RADIUS, 24, _lamp)
	var keys: Dictionary[float, String] = {0.0: less_key, 1.0: more_key}
	for share: float in keys:
		if keys[share] != "":
			_batch.add_rect(_cap(share), Color(UiFlightTheme.DARK, 0.9))
			_batch.add_rect_outline(_cap(share), 1.5, Color(UiFlightTheme.CYAN, 0.8))
	_batch.submit(_values)
	for share: float in keys:
		if keys[share] != "":
			var line: Vector2 = _texts.line(keys[share], VALUE_SIZE).get_size()
			var at: Vector2 = _cap(share).get_center() - Vector2(0.0, line.y * 0.5)
			_texts.add(keys[share], VALUE_SIZE, at, UiFlightTheme.WHITE, 0.5)
	_put(turns_text, STATE_SIZE, TURNS_Y, 130.0)
	_put(power_text(), VALUE_SIZE, VALUE_Y, VALUE_BOX.x - 6.0)
	_put(state_text, STATE_SIZE, STATE_Y, 128.0)
	_texts.flush(_values)
	_draw_usec += Time.get_ticks_usec() - t0


## Key at the end of the scale at no (0) or full power (1).
static func _cap(share: float) -> Rect2:
	var side: Vector2 = Vector2.UP.rotated(hand_angle(share))
	var middle: Vector2 = Vector2.ONE * HorizonDial.SIDE * 0.5 + side * CAP_AWAY
	return Rect2(middle - Vector2.ONE * CAP * 0.5, Vector2.ONE * CAP)


static func _arc(share: float) -> PackedVector2Array:
	var points: PackedVector2Array = []
	var steps: int = maxi(ceili(share * 60.0), 2)
	for i: int in steps + 1:
		var side: Vector2 = Vector2.UP.rotated(hand_angle(share * i / steps))
		points.append(Vector2.ONE * HorizonDial.SIDE * 0.5 + side * ARC.x)
	return points


## A line in the middle of the dial `y` below the hub, small enough for `room`.
func _put(text: String, font_size: int, y: float, room: float) -> void:
	while font_size > 10 and _texts.line(text, font_size).get_size().x > room:
		font_size -= 1
	var height: float = _texts.line(text, font_size).get_size().y
	var at: Vector2 = Vector2.ONE * HorizonDial.SIDE * 0.5 + Vector2(0.0, y - height * 0.5)
	_texts.add(text, font_size, at, UiFlightTheme.WHITE, 0.5)


## The hand has no tail: the revolutions stand below the hub.
func _draw_hand() -> void:
	AltimeterDial.add_hand(_hand, HAND, AltimeterDial.SHORT_TAIL)
