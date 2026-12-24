# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Entry of a host's address code (LAN) or a room code (internet) with an own key grid, so that touch,
## gamepad and keyboard work the same way and no system keyboard covers the screen. A hardware keyboard can also type.
class_name CodeEntry
extends VBoxContainer

## The entry changed; `code` is complete and correct, or "".
signal code_changed(code: String)

const COLUMNS: int = 11
## Below this height (phones with an enlarged display) all keys fit only with hint and code side by side.
const ONE_ROW_HEIGHT: float = 570.0
const BACKSPACE: String = "←"

var text: String = ""

## True for a RoomCode, false for a LanAddress code.
var is_room_code: bool = false

var _slots: CodeSlots
var _hint: Label
## Looks of the hint: normal and after a wrong code.
var _hint_types: Array[StringName] = []
var _keys: GridContainer


## `view` is the size of the viewport: phones get smaller parts, and very low ones hint and code in one row.
func _init(p_is_room_code: bool = false, view: Vector2 = Vector2(1920, 1080)) -> void:
	is_room_code = p_is_room_code
	var compact: bool = UiScreenTheme.is_compact(view)
	theme_type_variation = UiScreenTheme.small(UiWindowTheme.PAGE, compact)
	for type: StringName in [UiWindowTheme.CODE_CAPTION, UiWindowTheme.CODE_WRONG]:
		_hint_types.append(UiScreenTheme.small(type, compact))
	alignment = BoxContainer.ALIGNMENT_CENTER
	var panel: PanelContainer = PanelContainer.new()
	panel.theme_type_variation = UiScreenTheme.small(UiWindowTheme.ENTRY_PANEL, compact)
	panel.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(panel)
	var one_row: bool = view.y < ONE_ROW_HEIGHT
	var column: BoxContainer = UiKit.hbox() if one_row else UiKit.vbox(UiScreenTheme.TIGHT_COLUMN)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(column)
	_hint = UiKit.label("MP_ENTER_CODE", UiScreenTheme.small(UiWindowTheme.CODE_CAPTION, compact))
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(_hint)
	var row: HBoxContainer = UiKit.hbox(UiScreenTheme.ROW)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(row)
	_slots = CodeSlots.new(_length(), RoomCode.GROUP_LENGTH if is_room_code else LanAddress.GROUP_LENGTH, compact)
	var texture: Texture2D = UiScreenTheme.picture("icon_code_mark")
	var mark_size: Vector2 = texture.get_size() * (UiWindowTheme.COMPACT_SCALE if compact else UiWindowTheme.SCALE)
	for side: int in 2:
		var mark: TextureRect = UiScreenTheme.image(texture, mark_size)
		mark.flip_h = side == 1
		row.add_child(mark)
	row.add_child(_slots)
	row.move_child(_slots, 1)
	_keys = GridContainer.new()
	_keys.theme_type_variation = UiWindowTheme.KEYS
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
	key.theme_type_variation = UiWindowTheme.KEY
	key.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	key.custom_minimum_size = Vector2.ONE * UiKit.TOUCH_TARGET
	_keys.add_child(key)


func _refresh() -> void:
	_slots.set_text(text)
	var is_wrong: bool = text.length() == _length() and code() == ""
	_hint.text = "MP_CODE_WRONG" if is_wrong else "MP_ENTER_CODE"
	_hint.theme_type_variation = _hint_types[1 if is_wrong else 0]
	code_changed.emit(code())
