# SPDX-License-Identifier: GPL-2.0-only
## UI-HUD-BAND (M3-12): altitude band indicator, a 3-step vertical gauge (LOW/MID/HIGH from the
## bottom) whose highlight slides to the new band (`TRANSITION_S`), plus a "Band X" caption.
class_name HudBandGauge
extends HBoxContainer

const CELL: Vector2 = Vector2(30, 20)
const GAP: float = 3.0
const TRANSITION_S: float = 0.2
## i18n keys of the band names, indexed by AltitudeBand.Band.
const BAND_KEYS: Array[StringName] = [&"BAND_LOW", &"BAND_MID", &"BAND_HIGH"]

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
var _tween: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gauge = Control.new()
	_gauge.custom_minimum_size = Vector2(CELL.x, CELL.y * 3 + GAP * 2)
	_gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gauge.draw.connect(_draw_gauge)
	add_child(_gauge)
	_label = Label.new()
	_label.theme_type_variation = UiTheme.HUD_SMALL
	_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_child(_label)
	set_band(band, false)


func set_band(value: AltitudeBand.Band, animate: bool = true) -> void:
	band = value
	_label.text = tr("HUD_BAND") % band_name(band)
	if _tween != null:
		_tween.kill()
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
		_batch.add_rect(rect, Color(UiTheme.INK, 0.65))
		_batch.add_rect_outline(rect, 1.0, UiTheme.BORDER)
	var hy: float = (2.0 - highlight) * (CELL.y + GAP)
	_batch.add_rect(Rect2(Vector2(0, hy), CELL), UiTheme.ACCENT)
	_batch.submit(_gauge)
