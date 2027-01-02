# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Switch on a glass plate at the lower right of a computer screen (M8-41): pictogram, what it switches, the present
## choice and its key. A click works while the mouse pointer is free; when the mouse flies the aircraft, its buttons
## fire and only the key switches.
## `PilotSwitches` draws all of them together, which takes a third of the draw calls (M8-82).
class_name PilotSwitch
extends Control

signal switched
## Something shown on the plate is different now.
signal changed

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
## False on a narrow plate: only texts and key.
var has_picture: bool = true
## Height at the lower end of the plate that something else fills.
var foot: float = 0.0
## Bright frame: the key does something useful right now.
var is_lit: bool = false:
	set(on):
		if on != is_lit:
			is_lit = on
			changed.emit()

var _key: String = ""


func _init(p_action: StringName, p_title_key: String) -> void:
	action = p_action
	title_key = p_title_key
	custom_minimum_size = FULL
	size = FULL
	focus_mode = Control.FOCUS_NONE
	mouse_filter = Control.MOUSE_FILTER_STOP


## Takes over what is shown; draws only when something changed.
func show_choice(p_picture: Texture2D, p_value: String, p_is_spent: bool = false) -> void:
	var key: String = KeyNames.of(action) if has_key else ""
	if p_picture == picture and p_value == value and p_is_spent == is_spent and key == _key:
		return
	picture = p_picture
	value = p_value
	is_spent = p_is_spent
	_key = key
	changed.emit()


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


## Light behind the pictogram and the cap of the key, in the coordinates of the parent.
func add_shapes(batch: TriangleBatch, texts: TextCache) -> void:
	if is_lit:
		var frame: Rect2 = get_rect().grow(-4.0)
		batch.add_rect(frame, Color(UiFlightTheme.CYAN, 0.22))
		batch.add_rect_outline(frame.grow(1.5), 3.0, UiFlightTheme.CYAN)
	if _key != "":
		var cap: Rect2 = _cap(texts)
		batch.add_rect(cap, Color(UiFlightTheme.DARK, 0.9))
		batch.add_rect_outline(cap.grow(0.75), 1.5, Color(UiFlightTheme.CYAN, 0.8))


func draw_picture(item: CanvasItem) -> void:
	if picture == null or not has_picture:
		return
	var extent: Vector2 = picture.get_size() * (ICON / maxf(picture.get_width(), picture.get_height()))
	var middle: Vector2 = position + Vector2(PAD + ICON * 0.5, (size.y - foot) * 0.5)
	item.draw_texture_rect(picture, Rect2(middle - extent * 0.5, extent), false, _face())


func add_texts(texts: TextCache) -> void:
	var middle: float = position.y + (size.y - foot) * 0.5
	var left: float = position.x + PAD + (ICON + 12.0 if has_picture else 0.0)
	var right: float = position.x + size.x - PAD
	if _key != "":
		var cap: Rect2 = _cap(texts)
		var line: Vector2 = texts.line(_key, KEY_SIZE).get_size()
		texts.add(_key, KEY_SIZE, cap.get_center() - Vector2(0.0, line.y * 0.5), UiFlightTheme.WHITE, 0.5)
		right = cap.position.x - 8.0
	_put(texts, tr(title_key), TITLE_SIZE, Vector2(left, middle - 16.0), right - left, UiFlightTheme.DIM)
	_put(texts, value, VALUE_SIZE, Vector2(left, middle + 12.0), right - left, _face())


func _face() -> Color:
	return Color(UiFlightTheme.WHITE, SPENT if is_spent else 1.0)


func _cap(texts: TextCache) -> Rect2:
	var wide: float = maxf(CAP, texts.line(_key, KEY_SIZE).get_size().x + 12.0)
	return Rect2(position + Vector2(size.x - PAD - wide, (size.y - foot - CAP) * 0.5), Vector2(wide, CAP))


static func _put(texts: TextCache, text: String, font_size: int, at: Vector2, room: float, color: Color) -> void:
	while font_size > 10 and texts.line(text, font_size).get_size().x > room:
		font_size -= 1
	texts.add(text, font_size, at - Vector2(0.0, texts.line(text, font_size).get_size().y * 0.5), color)
