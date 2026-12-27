# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Engine power at the middle of the lower edge of a computer screen (M8-21, moved there by M8-41): the bar and the
## left text show the thrust set by the throttle as a share of full thrust, the right text the climb rate in m/s.
## Redrawn only when a shown value changes.
class_name ThrustGauge
extends Control

const HEIGHT: float = 92.0
const WIDEST: float = 440.0
const NARROWEST: float = 280.0
const PAD: float = 20.0
const FONT_SIZE: int = 21
const TEXT_Y: float = 27.0
## Rows of the bar, and of the ticks below it.
const BAR_ROWS: Vector2 = Vector2(46.0, 66.0)
const TICK_ROWS: Vector2 = Vector2(70.0, 80.0)
const TICKS: int = 20
const RATE_HZ: float = 10.0
## Share of the way to a new throttle setting per step.
const EASE: float = 0.35

var aircraft: Aircraft
var thrust: float = 0.0
## m/s, positive = climbing.
var climb: float = 0.0

var _plate: StyleBox
var _texts: TextCache
var _batch: TriangleBatch = TriangleBatch.new()
var _since: float = 1.0
var _draw_usec: int = 0


func _init() -> void:
	name = "ThrustGauge"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(NARROWEST, HEIGHT)


func _ready() -> void:
	_plate = get_theme_stylebox(&"panel", UiFlightTheme.GLASS_BOTTOM)
	_texts = TextCache.new(get_theme_font(&"font", UiFlightTheme.VALUE))


## Thrust that the throttle asks for as a share of full thrust: the airspeed it holds against the top speed.
static func thrust_of(def: AircraftDef, throttle: float) -> float:
	var end: float = def.max_speed if throttle >= 0.0 else def.min_speed
	return lerpf(def.cruise_speed, end, clampf(absf(throttle), 0.0, 1.0)) / def.max_speed


func thrust_text() -> String:
	return tr("HUD_THRUST") % roundi(thrust * 100.0)


func climb_text() -> String:
	return tr("HUD_CLIMB") % roundi(climb)


func take_draw_usec() -> int:
	var spent: int = _draw_usec
	_draw_usec = 0
	return spent


func _process(delta: float) -> void:
	_since += delta
	if aircraft == null or _since < 1.0 / RATE_HZ:
		return
	_since = 0.0
	refresh(EASE)


## Takes over the values of the aircraft; `share` of a new thrust per call (1 = at once).
func refresh(share: float = 1.0) -> void:
	var wanted: float = thrust_of(aircraft.definition, aircraft.flight.throttle)
	var next: float = lerpf(thrust, wanted, share)
	if absf(next - wanted) < 0.004:
		next = wanted
	var rate: float = roundf(aircraft.flight.vertical_speed)
	if is_equal_approx(next, thrust) and is_equal_approx(rate, climb):
		return
	thrust = next
	climb = rate
	queue_redraw()


## Column of a thrust (0..1) on a bar of a gauge `width` units wide.
static func bar_x(share: float, width: float) -> float:
	return lerpf(PAD, width - PAD, clampf(share, 0.0, 1.0))


func _draw() -> void:
	var t0: int = Time.get_ticks_usec()
	draw_style_box(_plate, Rect2(Vector2.ZERO, size))
	_batch.clear()
	var frame: Rect2 = Rect2(PAD, BAR_ROWS.x, size.x - PAD * 2.0, BAR_ROWS.y - BAR_ROWS.x)
	_batch.add_rect(frame, Color(UiTheme.INK, 0.55))
	var end: float = bar_x(thrust, size.x)
	_batch.add_rect(Rect2(PAD, frame.position.y + 3.0, end - PAD, frame.size.y - 6.0), UiFlightTheme.CYAN)
	_batch.add_rect_outline(frame, 1.5, Color(UiFlightTheme.WHITE, 0.75))
	for i: int in TICKS + 1:
		var whole: bool = i % 5 == 0
		var row: float = TICK_ROWS.y if whole else lerpf(TICK_ROWS.x, TICK_ROWS.y, 0.5)
		var x: float = bar_x(float(i) / TICKS, size.x)
		_batch.add_rect(Rect2(x - 1.0, TICK_ROWS.x, 2.0, row - TICK_ROWS.x), Color(UiFlightTheme.WHITE, 0.8))
	_batch.submit(self)
	_put(thrust_text(), PAD, 0.0)
	_put(climb_text(), size.x - PAD, 1.0)
	_draw_usec += Time.get_ticks_usec() - t0


## One of the two texts, small enough for half of the plate.
func _put(text: String, x: float, align: float) -> void:
	var font_size: int = FONT_SIZE
	while font_size > 12 and _texts.line(text, font_size).get_size().x > size.x * 0.5 - PAD - 6.0:
		font_size -= 1
	var height: float = _texts.line(text, font_size).get_size().y
	_texts.draw(self, text, font_size, Vector2(x, TEXT_Y - height * 0.5), UiFlightTheme.WHITE, align)
