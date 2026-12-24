# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## UI-HUD-WARN (M3-12): warning banner (missile, low HP, out of bounds) with the warning icon; the
## most urgent active warning is shown and pulses. Text + icon + pulse: colour is never the only
## carrier of meaning (docs/assets/14-ui.md §6).
class_name HudWarningBanner
extends HBoxContainer

enum Warning { NONE, BOUNDS, LOW_HP, MISSILE }

const TEXT: PackedStringArray = ["", "RETURN TO THE BATTLE AREA", "LOW HP", "MISSILE"]
const ICON_SIZE: Vector2 = Vector2(36, 36)
const PULSE_HZ: float = 2.0

var warning: Warning = Warning.NONE

var _icon: TextureRect
var _label: Label
var _time: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_CENTER
	_icon = TextureRect.new()
	_icon.texture = IconSet.texture(&"icon_lock_warning")
	_icon.custom_minimum_size = ICON_SIZE
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(_icon)
	_label = Label.new()
	_label.theme_type_variation = UiTheme.HUD
	add_child(_label)
	modulate = UiTheme.DANGER
	visible = false
	set_process(false)


## Most urgent of the active warnings (MISSILE > LOW_HP > BOUNDS).
static func most_urgent(missile: bool, low_hp: bool, out_of_bounds: bool) -> Warning:
	if missile:
		return Warning.MISSILE
	if low_hp:
		return Warning.LOW_HP
	if out_of_bounds:
		return Warning.BOUNDS
	return Warning.NONE


func set_warning(value: Warning) -> void:
	if value == warning:
		return
	warning = value
	_label.text = TEXT[warning]
	visible = warning != Warning.NONE
	set_process(visible)
	_time = 0.0


func current_text() -> String:
	return _label.text if visible else ""


func _process(delta: float) -> void:
	_time += delta
	modulate.a = 0.55 + 0.45 * absf(cos(_time * PI * PULSE_HZ))
