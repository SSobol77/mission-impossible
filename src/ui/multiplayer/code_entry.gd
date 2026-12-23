# SPDX-License-Identifier: GPL-2.0-only
## Entry of a host's address code (LAN) or a room code (internet) with an own key grid, so that touch,
## gamepad and keyboard work the same way and no system keyboard covers the screen. A hardware keyboard can also type.
class_name CodeEntry
extends VBoxContainer

## The entry changed; `code` is complete and correct, or "".
signal code_changed(code: String)

const COLUMNS: int = 11
const EMPTY: String = "_"
const BACKSPACE: String = "←"

var text: String = ""

## True for a RoomCode, false for a LanAddress code.
var is_room_code: bool = false

var _display: Label
var _hint: Label
var _keys: GridContainer


func _init(p_is_room_code: bool = false) -> void:
	is_room_code = p_is_room_code
	theme_type_variation = UiTheme.MENU_BOX
	# One row for hint and code: the key grid needs the height on phones.
	var row: HBoxContainer = HBoxContainer.new()
	add_child(row)
	_hint = UiKit.label("MP_ENTER_CODE")
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint.size_flags_vertical = Control.SIZE_FILL
	row.add_child(_hint)
	_display = UiKit.label("", UiTheme.HEADING)
	_display.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_display.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(_display)
	_keys = GridContainer.new()
	_keys.columns = COLUMNS
	_keys.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_child(_keys)
	for character: String in LanAddress.ALPHABET:
		_add_key(character, append_character.bind(character))
	_add_key(BACKSPACE, erase_last)
	_refresh()


func focus_first() -> void:
	(_keys.get_child(0) as Button).grab_focus()


func append_character(character: String) -> void:
	# The same substitutions as LanAddress.decode().
	var clean: String = character.to_upper().replace("O", "0").replace("I", "1").replace("L", "1")
	if clean.length() != 1 or not LanAddress.ALPHABET.contains(clean) or text.length() >= _length():
		return
	text += clean
	_refresh()


func erase_last() -> void:
	text = text.left(-1)
	_refresh()


func code() -> String:
	var is_valid: bool = RoomCode.is_valid(text) if is_room_code else not LanAddress.decode(text).is_empty()
	return text if is_valid else ""


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or not is_visible_in_tree():
		return
	if key.keycode == KEY_BACKSPACE:
		erase_last()
	elif key.unicode > 32 and not key.is_command_or_control_pressed():
		append_character(char(key.unicode))
	else:
		return
	get_viewport().set_input_as_handled()


func _length() -> int:
	return RoomCode.LENGTH if is_room_code else LanAddress.CODE_LENGTH


func _add_key(caption: String, action: Callable) -> void:
	var key: Button = UiKit.stepper(caption, action)
	key.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	key.custom_minimum_size = Vector2.ONE * UiKit.TOUCH_TARGET
	_keys.add_child(key)


func _refresh() -> void:
	var padded: String = text.rpad(_length(), EMPTY)
	_display.text = RoomCode.format(padded) if is_room_code else padded.insert(LanAddress.GROUP_LENGTH, "-")
	var is_wrong: bool = text.length() == _length() and code() == ""
	_hint.text = "MP_CODE_WRONG" if is_wrong else "MP_ENTER_CODE"
	_hint.modulate = UiTheme.DANGER if is_wrong else Color.WHITE
	code_changed.emit(code())
