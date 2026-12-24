# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Language button of the main menu (M7-08): a globe with the code of the language in use ("EN").
## Pressing it opens one button per `res://i18n/<tag>.json` (EN, PL, RU, ZH); choosing one stores
## `general/language` (Settings applies the locale and every translated control updates at once) and
## closes the choice. The globe is understood without reading the current language; tooltips show
## the native names. `row` holds the globe button and has room for another button beside it.
class_name LanguagePicker
extends VBoxContainer

## Emitted after a language was chosen (tag, e.g. "zh-Hans").
signal language_chosen(tag: String)

const GLOBE: Texture2D = preload("res://assets/ui/icons/ui_neu_icon_globe.svg")

## Settings node (`Settings` autoload by default; tests pass a store).
var store: Node
## tag -> button.
var buttons: Dictionary[String, Button] = {}
## Row of the globe button.
var row: HBoxContainer = UiKit.hbox()
var globe_button: Button = Button.new()

var _group: ButtonGroup = ButtonGroup.new()
var _choice: HFlowContainer = HFlowContainer.new()


func _init(p_store: Node = null) -> void:
	store = p_store
	theme_type_variation = UiTheme.MENU_BOX


func _ready() -> void:
	if store == null:
		store = Settings
	name = "LanguagePicker"
	_choice.name = "Choice"
	_choice.alignment = FlowContainer.ALIGNMENT_CENTER
	_choice.visible = false
	add_child(_choice)
	add_child(row)
	globe_button.name = "GlobeButton"
	globe_button.icon = GLOBE
	globe_button.expand_icon = true
	globe_button.tooltip_text = "MENU_LANGUAGE"
	# Language codes are never translated; the tooltip is.
	globe_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	globe_button.custom_minimum_size = Vector2(UiKit.MIN_STEPPER.x * 1.9, UiKit.TOUCH_TARGET)
	globe_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	globe_button.pressed.connect(_on_globe_pressed)
	row.add_child(globe_button)
	for tag: String in Localization.locales():
		var button: Button = Button.new()
		button.name = "Lang_" + tag.replace("-", "_")
		button.text = code_of(tag)
		button.tooltip_text = Localization.display_name(tag)
		button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		button.toggle_mode = true
		button.button_group = _group
		button.custom_minimum_size = UiKit.MIN_STEPPER
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.focus_mode = Control.FOCUS_ALL
		button.pressed.connect(choose.bind(tag))
		_choice.add_child(button)
		buttons[tag] = button
	refresh()


## Short upper-case code of a language tag: "en" -> "EN", "zh-Hans" -> "ZH".
static func code_of(tag: String) -> String:
	return tag.get_slice("-", 0).to_upper()


## Language currently in use: the TranslationServer locale when it is a loaded language, else the
## stored setting (explicit tag or the OS match for `auto`).
func current() -> String:
	var active: String = TranslationServer.get_locale()
	for tag: String in buttons:
		if Localization.godot_locale(tag) == active:
			return tag
	var value: StringName = store.call(&"get_value", &"general", &"language")
	return Localization.resolve(value)


func is_open() -> bool:
	return _choice.visible


## Closes the choice and gives the focus back to the globe button.
func close() -> void:
	_choice.hide()
	if globe_button.is_visible_in_tree():
		globe_button.grab_focus()


func choose(tag: String) -> void:
	UiSounds.play(UiSounds.TOGGLE)
	store.call(&"set_value", &"general", &"language", StringName(tag))
	refresh()
	close()
	language_chosen.emit(tag)


## Shows the language in use on the globe button and presses its button.
func refresh() -> void:
	var tag: String = current()
	globe_button.text = code_of(tag)
	for key: String in buttons:
		buttons[key].set_pressed_no_signal(key == tag)


func _on_globe_pressed() -> void:
	UiSounds.play(UiSounds.TAP)
	if is_open():
		close()
		return
	_choice.show()
	var used: String = current()
	if buttons.has(used):
		buttons[used].grab_focus()
