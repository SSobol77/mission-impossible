# SPDX-License-Identifier: GPL-2.0-only
## Row of language buttons (M7-08), one per `res://i18n/<tag>.json`, each labelled with the language's
## native name ("Polski", "Русский", "简体中文") so a player who cannot read the current language can
## still find their own. Pressing one stores `general/language` (Settings applies the locale and every
## translated control updates at once). The button of the language in use is pressed.
class_name LanguagePicker
extends HFlowContainer

## Emitted after a language was chosen (tag, e.g. "zh-Hans").
signal language_chosen(tag: String)

## Settings node (`Settings` autoload by default; tests pass a store).
var store: Node
## tag -> button.
var buttons: Dictionary[String, Button] = {}

var _group: ButtonGroup = ButtonGroup.new()


func _init(p_store: Node = null) -> void:
	store = p_store


func _ready() -> void:
	if store == null:
		store = Settings
	name = "LanguagePicker"
	alignment = FlowContainer.ALIGNMENT_CENTER
	for tag: String in Localization.locales():
		var button: Button = Button.new()
		button.name = "Lang_" + tag.replace("-", "_")
		button.text = Localization.display_name(tag)
		# Native names are never translated.
		button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		button.toggle_mode = true
		button.button_group = _group
		# Four native names share one row of the menu column (~760 units wide).
		button.custom_minimum_size = Vector2(UiKit.MIN_STEPPER.x * 1.6, UiKit.TOUCH_TARGET)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.focus_mode = Control.FOCUS_ALL
		button.pressed.connect(choose.bind(tag))
		add_child(button)
		buttons[tag] = button
	refresh()


## Language currently in use: the TranslationServer locale when it is a loaded language, else the
## stored setting (explicit tag or the OS match for `auto`).
func current() -> String:
	var active: String = TranslationServer.get_locale()
	for tag: String in buttons:
		if Localization.godot_locale(tag) == active:
			return tag
	var value: StringName = store.call(&"get_value", &"general", &"language")
	return Localization.resolve(value)


func choose(tag: String) -> void:
	UiSounds.play(UiSounds.TOGGLE)
	store.call(&"set_value", &"general", &"language", StringName(tag))
	refresh()
	language_chosen.emit(tag)


## Presses the button of the language in use.
func refresh() -> void:
	var tag: String = current()
	for key: String in buttons:
		buttons[key].set_pressed_no_signal(key == tag)
