# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Switch on a glass plate at the lower right of a computer screen (M8-41): pictogram, what it switches, the present
## choice and its key. A click works while the mouse pointer is free; when the mouse flies the aircraft, its buttons
## fire and only the key switches.
class_name PilotSwitch
extends Control

signal switched

const FULL: Vector2 = Vector2(232.0, 92.0)
const PAD: float = 16.0
const ICON: float = 40.0
const TITLE_SIZE: int = 16
const VALUE_SIZE: int = 21
const KEY_SIZE: int = 18
const CAP: float = 30.0
## Opacity of a weapon with nothing left.
const SPENT: float = 0.45

var action: StringName
var title_key: String
var picture: Texture2D
var value: String = ""
var is_spent: bool = false
## False: the key is read elsewhere, here only a click switches.
var takes_key: bool = true
## False: no key is shown, because the thing works by itself.
var has_key: bool = true
## Bright frame: the key does something useful right now.
var is_lit: bool = false:
	set(on):
		if on != is_lit:
			is_lit = on
			queue_redraw()

var _key: String = ""
var _plate: StyleBox
var _texts: TextCache


func _init(p_action: StringName, p_title_key: String) -> void:
	action = p_action
	title_key = p_title_key
	custom_minimum_size = FULL
	size = FULL
	focus_mode = Control.FOCUS_NONE
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	_plate = get_theme_stylebox(&"panel", UiFlightTheme.GLASS)
	_texts = TextCache.new(get_theme_font(&"font", UiFlightTheme.VALUE))


## Takes over what is shown; draws only when something changed.
func show_choice(p_picture: Texture2D, p_value: String, p_is_spent: bool = false) -> void:
	var key: String = KeyNames.of(action) if has_key else ""
	if p_picture == picture and p_value == value and p_is_spent == is_spent and key == _key:
		return
	picture = p_picture
	value = p_value
	is_spent = p_is_spent
	_key = key
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if takes_key and is_visible_in_tree() and event.is_action_pressed(action):
		get_viewport().set_input_as_handled()
		switched.emit()


func _gui_input(event: InputEvent) -> void:
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button == null or not button.pressed or button.button_index != MOUSE_BUTTON_LEFT:
		return
	if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		accept_event()
		switched.emit()


func _draw() -> void:
	draw_style_box(_plate, Rect2(Vector2.ZERO, size))
	if is_lit:
		draw_rect(Rect2(Vector2.ZERO, size).grow(-4.0), Color(UiFlightTheme.CYAN, 0.22))
		draw_rect(Rect2(Vector2.ZERO, size).grow(-4.0), UiFlightTheme.CYAN, false, 3.0)
	var middle: float = size.y * 0.5
	var face: Color = Color(UiFlightTheme.WHITE, SPENT if is_spent else 1.0)
	if picture != null:
		var extent: Vector2 = picture.get_size() * (ICON / maxf(picture.get_width(), picture.get_height()))
		draw_texture_rect(picture, Rect2(Vector2(PAD + ICON * 0.5, middle) - extent * 0.5, extent), false, face)
	var left: float = PAD + ICON + 12.0
	var right: float = size.x - PAD
	if _key != "":
		var wide: float = maxf(CAP, _texts.line(_key, KEY_SIZE).get_size().x + 12.0)
		var cap: Rect2 = Rect2(right - wide, middle - CAP * 0.5, wide, CAP)
		draw_rect(cap, Color(UiFlightTheme.DARK, 0.9))
		draw_rect(cap, Color(UiFlightTheme.CYAN, 0.8), false, 1.5)
		var line: Vector2 = _texts.line(_key, KEY_SIZE).get_size()
		_texts.draw(self, _key, KEY_SIZE, cap.get_center() - Vector2(0.0, line.y * 0.5), UiFlightTheme.WHITE, 0.5)
		right = cap.position.x - 8.0
	_put(tr(title_key), TITLE_SIZE, Vector2(left, middle - 16.0), right - left, UiFlightTheme.DIM)
	_put(value, VALUE_SIZE, Vector2(left, middle + 12.0), right - left, face)


func _put(text: String, font_size: int, at: Vector2, room: float, color: Color) -> void:
	while font_size > 10 and _texts.line(text, font_size).get_size().x > room:
		font_size -= 1
	_texts.draw(self, text, font_size, at - Vector2(0.0, _texts.line(text, font_size).get_size().y * 0.5), color)
