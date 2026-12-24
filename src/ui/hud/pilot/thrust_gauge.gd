# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Thrust gauge at the left edge of the view behind the aircraft (M8-21): the bar and the upper tab show the thrust
## set by the throttle as a share of full thrust, the lower tab and the scale beside the gauge the climb rate in m/s.
## Redrawn only when a shown value changes.
class_name ThrustGauge
extends Control

const PLATE: Vector2 = Vector2(132.0, 344.0)
const MIDDLE: float = 172.0
## Bar on the plate (tools/gen_flight_hud_art.py GAUGE_BAR): left and right edge in the middle, bend at the ends, rows.
const BAR: Vector3 = Vector3(41.0, 61.0, 25.0)
const BAR_ROWS: Vector2 = Vector2(53.0, 291.0)
const BEND_ROWS: float = 122.0
const BAR_STEPS: int = 24
## Climb scale: full deflection in m/s and in units, distance of its ticks from the edge.
const CLIMB_RANGE: float = 75.0
const CLIMB_REACH: float = 105.0
const CLIMB_LABEL: int = 50
const TICKS: int = 7
const SCALE_X: float = 104.0
const FONT_SIZE: int = 21
const TAB_TEXT_WIDTH: float = 112.0
const RATE_HZ: float = 10.0
## Share of the way to a new throttle setting per step.
const EASE: float = 0.35

var aircraft: Aircraft
var thrust: float = 0.0
## m/s, positive = climbing.
var climb: float = 0.0

var _plate: Texture2D
var _texts: TextCache
var _batch: TriangleBatch = TriangleBatch.new()
var _since: float = 1.0
var _draw_usec: int = 0


func _init() -> void:
	name = "ThrustGauge"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = PLATE + Vector2(70.0, 0.0)


func _ready() -> void:
	_plate = UiFlightTheme.picture("gauge")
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


func _draw() -> void:
	var t0: int = Time.get_ticks_usec()
	draw_texture_rect(_plate, Rect2(Vector2.ZERO, PLATE), false)
	_batch.clear()
	_add_bar()
	_add_scale()
	_batch.submit(self)
	_tab(thrust_text(), 27.0)
	_tab(climb_text(), 317.0)
	for value: int in [CLIMB_LABEL, 0, -CLIMB_LABEL]:
		var y: float = climb_y(value)
		var text: String = str(value).replace("-", "−")
		var height: float = _texts.line(text, FONT_SIZE).get_size().y
		_texts.draw(self, text, FONT_SIZE, Vector2(scale_x(y) + 36.0, y - height * 0.5), UiFlightTheme.WHITE)
	_draw_usec += Time.get_ticks_usec() - t0


## Row of a climb rate on the scale.
static func climb_y(rate: float) -> float:
	return MIDDLE - clampf(rate / CLIMB_RANGE, -1.0, 1.0) * CLIMB_REACH


## Left end of the scale's ticks at a row; it follows the edge of the plate.
static func scale_x(y: float) -> float:
	return SCALE_X + 20.0 * pow((y - MIDDLE) / BEND_ROWS, 2.0)


func _tab(text: String, middle: float) -> void:
	var font_size: int = FONT_SIZE
	while font_size > 12 and _texts.line(text, font_size).get_size().x > TAB_TEXT_WIDTH:
		font_size -= 1
	var height: float = _texts.line(text, font_size).get_size().y
	_texts.draw(self, text, font_size, Vector2(12.0, middle - height * 0.5), UiFlightTheme.WHITE)


func _add_bar() -> void:
	var top: float = lerpf(BAR_ROWS.y, BAR_ROWS.x, clampf(thrust, 0.0, 1.0))
	var last: PackedVector2Array = []
	for i: int in BAR_STEPS + 1:
		var y: float = lerpf(BAR_ROWS.y - 3.0, minf(top + 3.0, BAR_ROWS.y - 3.0), float(i) / BAR_STEPS)
		var bend: float = BAR.z * pow((y - MIDDLE) / BEND_ROWS, 2.0)
		var row: PackedVector2Array = [Vector2(BAR.x + bend + 3.0, y), Vector2(BAR.y + bend - 3.0, y)]
		if i > 0:
			var shade: float = 1.0 - absf(y - MIDDLE) / BEND_ROWS * 0.25
			var color: Color = Color(0.6 * shade, 0.86 * shade, 0.93 * shade)
			_batch.add_polygon([last[0], last[1], row[1], row[0]], color)
		last = row


func _add_scale() -> void:
	for i: int in range(-TICKS, TICKS + 1):
		var y: float = MIDDLE + i * CLIMB_REACH / TICKS
		var width: float = 34.0 if i == 0 else 15.0
		var x: float = scale_x(y) + (0.0 if i == 0 else 8.0)
		_batch.add_rect(Rect2(x, y - 1.2, width, 2.4), Color(UiFlightTheme.WHITE, 1.0 if i == 0 else 0.75))
	var at: float = climb_y(climb)
	var tip: Vector2 = Vector2(scale_x(at) - 2.0, at)
	_batch.add_polygon([tip + Vector2(10, 0), tip + Vector2(-6, -8), tip + Vector2(-6, 8)], UiFlightTheme.CYAN)
