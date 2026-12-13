# SPDX-License-Identifier: GPL-2.0-only
## UI-HUD-RADIO (M3-12): radio message box with the speaker's icon and the subtitle text; queued
## messages are shown one after another, each for its duration (4 s default in mission data).
class_name HudRadioBox
extends PanelContainer

const ICON_SIZE: Vector2 = Vector2(40, 40)
const SPEAKER_KEYS: PackedStringArray = ["COMMAND", "WINGMAN", "GROUND", "RED"]
## Speaker -> [unit icon, ally].
const SPEAKER_ICONS: Array[Array] = [[&"hq", true], [&"fighter", true], [&"tank", true], [&"fighter", false]]

var _queue: Array[ShowMessageActionDef] = []
var _left: float = 0.0
var _icon: TextureRect
var _label: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme_type_variation = UiTheme.HUD_PANEL
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	_icon = TextureRect.new()
	_icon.custom_minimum_size = ICON_SIZE
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_icon)
	_label = Label.new()
	_label.theme_type_variation = UiTheme.HUD_SMALL
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_label)
	visible = false
	set_process(false)


func enqueue(message: ShowMessageActionDef) -> void:
	_queue.append(message)
	if _left <= 0.0:
		_next()


## Text shown now ("" when hidden).
func current_text() -> String:
	return _label.text if visible else ""


func _process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		_next()


func _next() -> void:
	if _queue.is_empty():
		visible = false
		_left = 0.0
		set_process(false)
		return
	var message: ShowMessageActionDef = _queue.pop_front()
	var speaker: int = clampi(message.speaker, 0, SPEAKER_KEYS.size() - 1)
	_label.text = "%s: %s" % [SPEAKER_KEYS[speaker], tr(message.text_key)]
	var icon: Array = SPEAKER_ICONS[speaker]
	var unit: StringName = icon[0]
	var ally: bool = icon[1]
	_icon.texture = IconSet.unit_icon(unit, ally)
	visible = true
	_left = message.duration_s
	set_process(true)
