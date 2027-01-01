# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Engine power at the middle of the lower edge of a computer screen (M8-21, moved there by M8-41): the bar and the
## left text show the thrust set by the throttle as a share of full thrust, the right text the climb rate in m/s.
## The keys that move the engine lever stand at the ends of the bar (M8-64). Redrawn only when a shown value changes.
## With segment physics (M8-86) the bar is the power of the engine from 0 to 100 % as it follows the lever, and a second
## row names the state of the engine with its key and the revolutions of the propeller or turbine.
class_name ThrustGauge
extends Control

const HEIGHT: float = 92.0
## Height of the row with the state of the engine.
const ENGINE_ROW: float = 26.0
const RPM_STEP: float = 10.0
const WIDEST: float = 440.0
const NARROWEST: float = 280.0
const PAD: float = 20.0
const FONT_SIZE: int = 21
## Side of a key at an end of the bar.
const CAP: float = 28.0
const CAP_SIZE: int = 20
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

## Names of the keys for less and more thrust; empty when the device in use has none.
var less_key: String = ""
var more_key: String = ""

## State of the engine and its revolutions; "" without segment physics.
var engine_text: String = ""
var rpm_text: String = ""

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


## Height that the gauge needs for this aircraft.
func height() -> float:
	return HEIGHT + ENGINE_ROW if _plant() != null else HEIGHT


func _plant() -> PowerPlant:
	if aircraft == null or aircraft.flight == null or aircraft.flight.airframe == null:
		return null
	return aircraft.flight.airframe.power_plant()


## Name of the state of the engine and the key that switches it.
static func state_of(plant: PowerPlant) -> String:
	var state: String = "HUD_ENGINE_ON"
	if not plant.is_running():
		state = "HUD_ENGINE_START" if plant.is_starting() else "HUD_ENGINE_OFF"
	var key: String = KeyNames.of(InputActions.ENGINE)
	var text: String = TranslationServer.translate(state)
	return text if key == "" else "%s  [%s]" % [text, key]


func thrust_text() -> String:
	return tr("HUD_THRUST" if _plant() == null else "HUD_POWER") % roundi(thrust * 100.0)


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
	var plant: PowerPlant = _plant()
	var wanted: float = thrust_of(aircraft.definition, aircraft.flight.throttle) if plant == null else plant.power
	var state: String = "" if plant == null else state_of(plant)
	var turns: String = "" if plant == null else tr("HUD_RPM") % roundi(snappedf(plant.rpm(), RPM_STEP))
	var next: float = lerpf(thrust, wanted, share)
	if absf(next - wanted) < 0.004:
		next = wanted
	var rate: float = roundf(ClimbAid.shown(aircraft.flight))
	var less: String = KeyNames.of(InputActions.THRUST_LESS)
	var more: String = KeyNames.of(InputActions.THRUST_MORE)
	var is_same_engine: bool = state == engine_text and turns == rpm_text
	if (
		is_same_engine
		and is_equal_approx(next, thrust)
		and is_equal_approx(rate, climb)
		and less == less_key
		and more == more_key
	):
		return
	engine_text = state
	rpm_text = turns
	less_key = less
	more_key = more
	thrust = next
	climb = rate
	queue_redraw()


## Column of a thrust (0..1) on a bar of a gauge `width` units wide that ends `inset` units from its edges.
static func bar_x(share: float, width: float, inset: float = PAD) -> float:
	return lerpf(inset, width - inset, clampf(share, 0.0, 1.0))


func _draw() -> void:
	var t0: int = Time.get_ticks_usec()
	draw_style_box(_plate, Rect2(Vector2.ZERO, size))
	_batch.clear()
	var with_keys: bool = less_key != "" and more_key != ""
	var inset: float = PAD + CAP + 8.0 if with_keys else PAD
	var frame: Rect2 = Rect2(inset, BAR_ROWS.x, size.x - inset * 2.0, BAR_ROWS.y - BAR_ROWS.x)
	_batch.add_rect(frame, Color(UiTheme.INK, 0.55))
	var end: float = bar_x(thrust, size.x, inset)
	_batch.add_rect(Rect2(inset, frame.position.y + 3.0, end - inset, frame.size.y - 6.0), UiFlightTheme.CYAN)
	_batch.add_rect_outline(frame, 1.5, Color(UiFlightTheme.WHITE, 0.75))
	for i: int in TICKS + 1:
		var whole: bool = i % 5 == 0
		var row: float = TICK_ROWS.y if whole else lerpf(TICK_ROWS.x, TICK_ROWS.y, 0.5)
		var x: float = bar_x(float(i) / TICKS, size.x, inset)
		_batch.add_rect(Rect2(x - 1.0, TICK_ROWS.x, 2.0, row - TICK_ROWS.x), Color(UiFlightTheme.WHITE, 0.8))
	var keys: Dictionary[float, String] = {PAD: less_key, size.x - PAD - CAP: more_key}
	for left: float in keys if with_keys else {}:
		_batch.add_rect(_cap(left), Color(UiFlightTheme.DARK, 0.9))
		_batch.add_rect_outline(_cap(left), 1.5, Color(UiFlightTheme.CYAN, 0.8))
	_batch.submit(self)
	for left: float in keys if with_keys else {}:
		var line: Vector2 = _texts.line(keys[left], CAP_SIZE).get_size()
		var at: Vector2 = _cap(left).get_center() - Vector2(0.0, line.y * 0.5)
		_texts.add(keys[left], CAP_SIZE, at, UiFlightTheme.WHITE, 0.5)
	_put(thrust_text(), PAD, 0.0)
	_put(climb_text(), size.x - PAD, 1.0)
	if engine_text != "":
		_put(engine_text, PAD, 0.0, HEIGHT)
		_put(rpm_text, size.x - PAD, 1.0, HEIGHT)
	_texts.flush(self)
	_draw_usec += Time.get_ticks_usec() - t0


static func _cap(left: float) -> Rect2:
	return Rect2(left, (BAR_ROWS.x + BAR_ROWS.y - CAP) * 0.5, CAP, CAP)


## One of the two texts, small enough for half of the plate.
func _put(text: String, x: float, align: float, y: float = TEXT_Y) -> void:
	var font_size: int = FONT_SIZE
	while font_size > 12 and _texts.line(text, font_size).get_size().x > size.x * 0.5 - PAD - 6.0:
		font_size -= 1
	var height: float = _texts.line(text, font_size).get_size().y
	_texts.add(text, font_size, Vector2(x, y - height * 0.5), UiFlightTheme.WHITE, align)
