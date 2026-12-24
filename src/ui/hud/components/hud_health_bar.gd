# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## UI-HUD-HP (M3-12): segmented health bar with an "HP n%" caption; flashes red under `LOW_RATIO`.
## With enlarged text (accessibility text scale) the caption stands beside the bar instead of above it,
## which keeps the status panel low enough to stay off the player's aircraft on phones.
## Redraws only when the value or the flash phase changes.
class_name HudHealthBar
extends BoxContainer

const SEGMENTS: int = 10
const GAP: float = 3.0
const BAR_SIZE: Vector2 = Vector2(240, 16)
## Smallest bar width beside the caption.
const BAR_MIN_WIDTH_ROW: float = 160.0
const LOW_RATIO: float = 0.25
const FLASH_HZ: float = 3.0

var ratio: float = 1.0

var _batch: TriangleBatch = TriangleBatch.new()
var _label: Label
var _bar: Control
var _flash_time: float = 0.0
var _flash_on: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label = Label.new()
	_label.theme_type_variation = UiTheme.HUD_SMALL
	add_child(_label)
	_bar = Control.new()
	_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.draw.connect(_draw_bar)
	add_child(_bar)
	_arrange()
	set_ratio(ratio)


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and _bar != null:
		_arrange()


func _arrange() -> void:
	vertical = Accessibility.text_scale <= 1.0
	_bar.custom_minimum_size = Vector2(BAR_SIZE.x if vertical else BAR_MIN_WIDTH_ROW, BAR_SIZE.y)


func set_ratio(value: float) -> void:
	ratio = clampf(value, 0.0, 1.0)
	_label.text = tr("HUD_HP") % roundi(ratio * 100.0)
	set_process(is_low())
	if not is_low():
		_flash_on = false
	_bar.queue_redraw()


func is_low() -> bool:
	return ratio > 0.0 and ratio < LOW_RATIO


func caption() -> String:
	return _label.text


## Segments lit for a ratio (a partly filled segment counts as lit).
static func lit_segments(value: float) -> int:
	return ceili(clampf(value, 0.0, 1.0) * SEGMENTS - 0.001)


func _process(delta: float) -> void:
	_flash_time += delta
	var on: bool = fmod(_flash_time * FLASH_HZ, 1.0) < 0.5
	if on != _flash_on:
		_flash_on = on
		_bar.queue_redraw()


func _draw_bar() -> void:
	var size: Vector2 = _bar.size
	var seg_w: float = (size.x - GAP * (SEGMENTS - 1)) / SEGMENTS
	var lit: int = lit_segments(ratio)
	var fill: Color = UiTheme.ACCENT
	if is_low():
		fill = UiTheme.DANGER if _flash_on else UiTheme.DANGER.darkened(0.45)
	# One triangle batch: one draw call instead of two per segment (M6-06).
	_batch.clear()
	for i: int in SEGMENTS:
		var rect: Rect2 = Rect2(Vector2(i * (seg_w + GAP), 0.0), Vector2(seg_w, size.y))
		_batch.add_rect(rect, fill if i < lit else Color(UiTheme.INK, 0.65))
		_batch.add_rect_outline(rect, 1.0, UiTheme.BORDER)
	_batch.submit(_bar)
