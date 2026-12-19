# SPDX-License-Identifier: GPL-2.0-only
## Settings screen content (M5-09, docs/06-controls-ux.md §3): tabs Controls, Graphics, Audio,
## Language and Accessibility. Every control is bound to one `Settings` key: it shows the stored
## value and writes each change at once (Settings saves to `user://settings.cfg` immediately).
## `store` is the Settings node (the autoload by default; tests pass their own instance).
class_name SettingsPanel
extends PanelContainer

signal closed

enum Kind { TOGGLE, SLIDER, CHOICE }

## Tab title key -> rows. A row: [section, key, label key, kind, options]. Sliders take
## [min, max, step]; choices take the allowed values in display order.
const TABS: Array[Array] = [
	[
		"SET_TAB_CONTROLS",
		[
			[&"controls", &"auto_fire", "SET_AUTO_FIRE", Kind.TOGGLE, []],
			[&"controls", &"aim_assist", "SET_AIM_ASSIST", Kind.TOGGLE, []],
			[&"controls", &"tilt_steering", "SET_TILT_STEERING", Kind.TOGGLE, []],
			[&"controls", &"left_handed", "SET_LEFT_HANDED", Kind.TOGGLE, []],
			[&"controls", &"touch_scale", "SET_TOUCH_SCALE", Kind.SLIDER, [0.75, 1.5, 0.05]],
			[&"controls", &"touch_opacity", "SET_TOUCH_OPACITY", Kind.SLIDER, [0.3, 1.0, 0.05]],
			[&"controls", &"stick_dead_zone", "SET_STICK_DEAD_ZONE", Kind.SLIDER, [0.0, 0.4, 0.01]],
			[&"controls", &"gamepad_dead_zone", "SET_PAD_DEAD_ZONE", Kind.SLIDER, [0.0, 0.4, 0.01]],
			[&"controls", &"gamepad_response_exponent", "SET_PAD_RESPONSE", Kind.SLIDER, [1.0, 3.0, 0.1]],
		],
	],
	[
		"SET_TAB_GRAPHICS",
		[
			[&"graphics", &"quality_tier", "SET_QUALITY", Kind.CHOICE, [&"auto", &"low", &"medium", &"high"]],
			[&"graphics", &"frame_cap", "SET_FRAME_CAP", Kind.CHOICE, [30, 60, 120]],
			[&"graphics", &"battery_saver", "SET_BATTERY_SAVER", Kind.TOGGLE, []],
		],
	],
	[
		"SET_TAB_AUDIO",
		[
			[&"audio", &"master", "SET_MASTER", Kind.SLIDER, [0.0, 1.0, 0.05]],
			[&"audio", &"music", "SET_MUSIC", Kind.SLIDER, [0.0, 1.0, 0.05]],
			[&"audio", &"sfx", "SET_SFX", Kind.SLIDER, [0.0, 1.0, 0.05]],
			[&"audio", &"voice", "SET_VOICE", Kind.SLIDER, [0.0, 1.0, 0.05]],
		],
	],
	[
		"SET_TAB_LANGUAGE",
		# Options come from the language files at runtime (see `language_options()`).
		[[&"general", &"language", "SET_LANGUAGE", Kind.CHOICE, []]],
	],
	[
		"SET_TAB_ACCESSIBILITY",
		[
			[&"accessibility", &"colorblind_mode", "SET_COLORBLIND", Kind.TOGGLE, []],
			[&"accessibility", &"text_scale", "SET_TEXT_SCALE", Kind.SLIDER, [0.8, 1.5, 0.05]],
			[&"accessibility", &"reduce_shake", "SET_REDUCE_SHAKE", Kind.TOGGLE, []],
			[&"accessibility", &"reduce_flashes", "SET_REDUCE_FLASHES", Kind.TOGGLE, []],
			[&"accessibility", &"hold_to_toggle", "SET_HOLD_TO_TOGGLE", Kind.TOGGLE, []],
			[&"accessibility", &"subtitles", "SET_SUBTITLES", Kind.TOGGLE, []],
		],
	],
]
## Display text of choice values that are not numbers (translation keys).
const CHOICE_TEXT: Dictionary = {
	&"auto": "SET_VALUE_AUTO",
	&"low": "SET_VALUE_LOW",
	&"medium": "SET_VALUE_MEDIUM",
	&"high": "SET_VALUE_HIGH",
}
const ROW_HEIGHT: float = UiKit.TOUCH_TARGET

var store: Node
var tabs: TabContainer
var back_button: Button
## M8-06: copies `Diagnostics` report to the clipboard; `diagnostics_note` confirms it.
var diagnostics_button: Button
var diagnostics_note: Label
## "section/key" -> the control bound to it.
var controls: Dictionary[String, Control] = {}


func _init(p_store: Node = null) -> void:
	store = p_store


func _ready() -> void:
	if store == null:
		store = Settings
	name = "SettingsPanel"
	# Fits next to the menu art on a 20:9 phone after UiScale (M6-08).
	custom_minimum_size = Vector2(800, 0)
	_build()


## All rows of every tab (used by tests and to check that every setting has a control).
static func all_rows() -> Array[Array]:
	var out: Array[Array] = []
	for tab: Array in TABS:
		var rows: Array = tab[1]
		for row: Array in rows:
			if row[0] == &"general" and row[1] == &"language":
				var filled: Array = row.duplicate()
				filled[4] = language_options()
				out.append(filled)
			else:
				out.append(row)
	return out


## `auto` followed by every language tag of res://i18n/*.json (M7-08): a new language file adds
## an entry here without a code change.
static func language_options() -> Array:
	var out: Array = [&"auto"]
	for tag: String in Localization.locales():
		out.append(StringName(tag))
	return out


static func path_of(section: StringName, key: StringName) -> String:
	return "%s/%s" % [section, key]


func control_for(section: StringName, key: StringName) -> Control:
	return controls.get(path_of(section, key))


## Re-reads every value from the store (e.g. after reset or when shown again).
func refresh() -> void:
	for row: Array in all_rows():
		var section: StringName = row[0]
		var key: StringName = row[1]
		var kind: Kind = row[3]
		var control: Control = control_for(section, key)
		var value: Variant = store.call("get_value", section, key)
		if kind == Kind.TOGGLE:
			var toggle: CheckButton = control
			var on: bool = value
			toggle.set_pressed_no_signal(on)
		elif kind == Kind.SLIDER:
			var slider: HSlider = control
			var amount: float = value
			slider.set_value_no_signal(amount)
		else:
			var choice: OptionButton = control
			var options: Array = row[4]
			choice.select(maxi(options.find(value), 0))


func focus_first() -> void:
	tabs.get_tab_bar().grab_focus()


func close() -> void:
	closed.emit()


## Puts the local diagnostic report (ADR-011: nothing is sent anywhere) on the clipboard.
func copy_diagnostics() -> String:
	var tier: String = str(Quality.setting_name(Quality.current_tier()))
	var text: String = Diagnostics.copy_report(tier)
	diagnostics_note.visible = true
	return text


func _build() -> void:
	var box: VBoxContainer = UiKit.vbox()
	add_child(box)
	box.add_child(UiKit.label("MENU_SETTINGS", UiTheme.HEADING))
	tabs = TabContainer.new()
	tabs.name = "Tabs"
	tabs.custom_minimum_size = Vector2(0, 560)
	box.add_child(tabs)
	for tab: Array in TABS:
		var title: String = tab[0]
		var page: VBoxContainer = UiKit.vbox()
		page.name = title
		tabs.add_child(page)
		# Titles, labels and items hold translation keys: they follow a language change at once.
		tabs.set_tab_title(tabs.get_tab_count() - 1, title)
		var rows: Array = tab[1]
		for row: Array in rows:
			page.add_child(_row(_filled(row)))
	var footer: HBoxContainer = UiKit.hbox()
	box.add_child(footer)
	back_button = UiKit.button("CAMPAIGN_BACK", close, UiSounds.BACK)
	back_button.name = "BackButton"
	back_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(back_button)
	diagnostics_button = UiKit.button("SET_COPY_DIAGNOSTICS", copy_diagnostics)
	diagnostics_button.name = "DiagnosticsButton"
	diagnostics_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(diagnostics_button)
	diagnostics_note = UiKit.label("SET_DIAGNOSTICS_COPIED")
	diagnostics_note.name = "DiagnosticsNote"
	diagnostics_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	diagnostics_note.visible = false
	box.add_child(diagnostics_note)
	refresh()


## The row as `all_rows()` returns it (runtime language options filled in).
static func _filled(row: Array) -> Array:
	for candidate: Array in all_rows():
		if candidate[0] == row[0] and candidate[1] == row[1]:
			return candidate
	return row


func _row(row: Array) -> Control:
	var section: StringName = row[0]
	var key: StringName = row[1]
	var text: String = row[2]
	var kind: Kind = row[3]
	var options: Array = row[4]
	var control: Control
	match kind:
		Kind.TOGGLE:
			control = _toggle(section, key, text)
		Kind.SLIDER:
			control = _slider(section, key, options)
		_:
			control = _choice(section, key, options)
	control.name = String(key)
	control.focus_mode = Control.FOCUS_ALL
	control.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	controls[path_of(section, key)] = control
	if kind == Kind.TOGGLE:
		return control
	var line: HBoxContainer = UiKit.hbox()
	var label: Label = UiKit.label(text)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(label)
	line.add_child(control)
	return line


func _toggle(section: StringName, key: StringName, text: String) -> CheckButton:
	var toggle: CheckButton = CheckButton.new()
	toggle.text = text
	toggle.toggled.connect(func(on: bool) -> void: _write(section, key, on))
	return toggle


func _slider(section: StringName, key: StringName, range_def: Array) -> HSlider:
	var slider: HSlider = HSlider.new()
	slider.min_value = range_def[0]
	slider.max_value = range_def[1]
	slider.step = range_def[2]
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value_changed.connect(func(v: float) -> void: _write(section, key, v))
	return slider


func _choice(section: StringName, key: StringName, options: Array) -> OptionButton:
	var choice: OptionButton = OptionButton.new()
	for option: Variant in options:
		var tag: String = str(option)
		if section == &"general" and key == &"language" and Localization.has_locale(tag):
			# A language is always shown by its native name, never translated.
			choice.add_item(Localization.display_name(tag))
			choice.set_item_auto_translate_mode(choice.item_count - 1, Node.AUTO_TRANSLATE_MODE_DISABLED)
		else:
			var item: String = CHOICE_TEXT.get(option, tag)
			choice.add_item(item)
	choice.item_selected.connect(func(index: int) -> void: _write(section, key, options[index]))
	return choice


func _write(section: StringName, key: StringName, value: Variant) -> void:
	UiSounds.play(UiSounds.TOGGLE)
	store.call("set_value", section, key, value)
