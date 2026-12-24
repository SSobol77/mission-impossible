# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## UI-HUD-BAND (M3-12): altitude band indicator, a 3-step vertical gauge (LOW/MID/HIGH from the
## bottom), plus the word "Band:", the name of the band and, with `aircraft` set, the height in metres. The highlight
## follows the aircraft; without one the highlight slides to the new band (`TRANSITION_S`).
class_name HudBandGauge
extends HBoxContainer

const CELL: Vector2 = Vector2(37, 25)
const GAP: float = 3.0
const TRANSITION_S: float = 0.2
## i18n keys of the band names, indexed by AltitudeBand.Band.
const BAND_KEYS: Array[StringName] = [&"BAND_LOW", &"BAND_MID", &"BAND_HIGH"]

## Aircraft whose height is shown; null = bands only.
var aircraft: Aircraft
var band: AltitudeBand.Band = AltitudeBand.Band.MID
## Highlight position in bands (0 = LOW .. 2 = HIGH); animated.
var highlight: float = 1.0:
	set(value):
		highlight = value
		if _gauge != null:
			_gauge.queue_redraw()

var _batch: TriangleBatch = TriangleBatch.new()
var _gauge: Control
var _label: Label
var _height: Label
var _tween: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gauge = Control.new()
	_gauge.custom_minimum_size = Vector2(CELL.x, CELL.y * 3 + GAP * 2)
	_gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gauge.draw.connect(_draw_gauge)
	add_child(_gauge)
	var lines: VBoxContainer = VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.theme_type_variation = UiFlightTheme.TIGHT
	add_child(lines)
	var word: Label = _line(UiFlightTheme.CAPTION)
	word.text = tr("HUD_BAND_CAPTION")
	_label = _line(UiFlightTheme.VALUE)
	_height = _line(UiFlightTheme.VALUE)
	_height.visible = false
	for label: Label in [word, _label, _height]:
		lines.add_child(label)
	set_band(band, false)


static func _line(variation: StringName) -> Label:
	var label: Label = Label.new()
	label.theme_type_variation = variation
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _process(_delta: float) -> void:
	if aircraft == null:
		return
	var metres: float = aircraft.flight.position.y
	var place: float = level_of(metres, aircraft.flight.bands)
	if not is_equal_approx(place, highlight):
		highlight = place
	# A new text is shaped again, so it changes only every 10 m.
	var text: String = OffscreenIndicators.distance_text(metres)
	if _height.text != text:
		_height.text = text
	_height.visible = true


## Height as a position between the bands: 0 = LOW, 1 = MID, 2 = HIGH.
static func level_of(metres: float, bands: AltitudeBandsDef) -> float:
	if metres <= bands.mid_height:
		return clampf(inverse_lerp(bands.low_height, bands.mid_height, metres), 0.0, 1.0)
	return 1.0 + clampf(inverse_lerp(bands.mid_height, bands.high_height, metres), 0.0, 1.0)


func set_band(value: AltitudeBand.Band, animate: bool = true) -> void:
	band = value
	_label.text = band_name(band)
	if _tween != null:
		_tween.kill()
	if aircraft != null:
		return
	if animate and is_inside_tree():
		_tween = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		_tween.tween_property(self, ^"highlight", float(band), TRANSITION_S)
	else:
		highlight = float(band)


## Name of `value` in the current language.
static func band_name(value: AltitudeBand.Band) -> String:
	return TranslationServer.translate(BAND_KEYS[value])


func caption() -> String:
	return _label.text


func _draw_gauge() -> void:
	# One triangle batch: one draw call instead of seven (M6-06).
	_batch.clear()
	for i: int in 3:
		var y: float = (2 - i) * (CELL.y + GAP)
		var rect: Rect2 = Rect2(Vector2(0, y), CELL)
		_batch.add_rect(rect, Color(UiTheme.INK, 0.55))
		_batch.add_rect_outline(rect, 1.5, Color(UiFlightTheme.CYAN, 0.45))
	var hy: float = (2.0 - highlight) * (CELL.y + GAP)
	_batch.add_rect(Rect2(Vector2(0, hy), CELL), UiFlightTheme.CYAN)
	_batch.submit(_gauge)
