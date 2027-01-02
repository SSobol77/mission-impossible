# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## UI-HUD-HP (M3-12): segmented health bar with an "HP n%" caption; flashes red under `LOW_RATIO`.
## With enlarged text (accessibility text scale) the caption stands beside the bar instead of above it,
## which keeps the status panel low enough to stay off the player's aircraft on phones.
## Damage drains the bar smoothly and leaves a light trail for a moment (M8-19).
## Redraws only while something changes.
class_name HudHealthBar
extends BoxContainer

const SEGMENTS: int = 10
const GAP: float = 4.0
const BAR_SIZE: Vector2 = Vector2(240, 25)
## Height of the bar without a frame on a glass panel (M8-21).
const PLAIN_HEIGHT: float = 20.0
## Thin frame around the segments and its distance from them.
const FRAME: float = 1.5
const INSET: float = 4.0
## Smallest bar width beside the caption.
const BAR_MIN_WIDTH_ROW: float = 160.0
const LOW_RATIO: float = 0.25
const FLASH_HZ: float = 3.0
## Share of the bar that the trail loses per second.
const TRAIL_RATE: float = 0.6

## False: no frame and a small caption, for a glass panel; set before the bar enters the tree.
var framed: bool = true
## The caption always stands beside the bar, which saves height (M8-111).
var beside: bool = false:
	set(value):
		beside = value
		if _bar != null:
			_arrange()
var ratio: float = 1.0
## Where the trail of the last damage ends.
var trail: float = 1.0

var _batch: TriangleBatch = TriangleBatch.new()
var _label: Label
var _bar: Control
var _flash_time: float = 0.0
var _flash_on: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label = Label.new()
	_label.theme_type_variation = UiFlightTheme.VALUE if framed else UiFlightTheme.PILOT_VALUE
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
	vertical = Accessibility.text_scale <= 1.0 and not beside
	var height: float = BAR_SIZE.y if framed else PLAIN_HEIGHT
	_bar.custom_minimum_size = Vector2(BAR_SIZE.x if vertical else BAR_MIN_WIDTH_ROW, height)


func set_ratio(value: float) -> void:
	ratio = clampf(value, 0.0, 1.0)
	_label.text = tr("HUD_HP") % roundi(ratio * 100.0)
	if not is_inside_tree() or trail < ratio:
		trail = ratio
	set_process(is_low() or trail > ratio)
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
	if trail > ratio:
		trail = maxf(trail - TRAIL_RATE * delta, ratio)
		_bar.queue_redraw()
		if trail <= ratio and not is_low():
			set_process(false)
	if not is_low():
		return
	_flash_time += delta
	var on: bool = fmod(_flash_time * FLASH_HZ, 1.0) < 0.5
	if on != _flash_on:
		_flash_on = on
		_bar.queue_redraw()


func _draw_bar() -> void:
	var inner: Rect2 = Rect2(Vector2.ZERO, _bar.size).grow(-INSET if framed else 0.0)
	var segment: float = (inner.size.x - GAP * (SEGMENTS - 1)) / SEGMENTS
	var lit: int = lit_segments(ratio)
	var fading: int = lit_segments(trail)
	var fill: Color = UiFlightTheme.CYAN
	if is_low():
		fill = UiTheme.DANGER if _flash_on else UiTheme.DANGER.darkened(0.45)
	# One triangle batch: one draw call instead of two per segment (M6-06).
	_batch.clear()
	if framed:
		_batch.add_rect(Rect2(Vector2.ZERO, _bar.size), Color(UiTheme.INK, 0.45))
		_batch.add_rect_outline(Rect2(Vector2.ZERO, _bar.size), FRAME, fill)
	for i: int in SEGMENTS:
		var at: Vector2 = inner.position + Vector2(i * (segment + GAP), 0.0)
		var color: Color = Color(UiTheme.INK, 0.55)
		if i < lit:
			color = fill
		elif i < fading:
			color = Color(UiFlightTheme.WHITE, 0.75)
		_batch.add_rect(Rect2(at, Vector2(segment, inner.size.y)), color)
	_batch.submit(_bar)
