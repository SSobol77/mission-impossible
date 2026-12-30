# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Settings screen content (M5-09, look of M8-17, docs/06-controls-ux.md §3): tabs Controls, Graphics, Audio,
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
			[&"controls", &"flight_assist", "SET_FLIGHT_ASSIST", Kind.CHOICE, [&"auto", &"on", &"manual"]],
			[&"controls", &"ground_assist", "SET_GROUND_ASSIST", Kind.TOGGLE, []],
			[&"controls", &"tilt_steering", "SET_TILT_STEERING", Kind.TOGGLE, []],
			[&"controls", &"stick_smoothing", "SET_STICK_SMOOTHING", Kind.SLIDER, [0.0, 1.0, 0.05]],
			[&"controls", &"flight_view", "SET_FLIGHT_VIEW", Kind.CHOICE, [&"behind", &"above", &"pilot"]],
			[&"controls", &"joystick", "SET_JOYSTICK", Kind.TOGGLE, []],
			[&"controls", &"joystick_layout", "SET_JOYSTICK_LAYOUT", Kind.CHOICE, [&"auto", &"stick", &"gamepad"]],
			[&"controls", &"joystick_throttle", "SET_JOYSTICK_THROTTLE", Kind.CHOICE, [&"axis_3", &"axis_4", &"off"]],
			[&"controls", &"mouse_flight", "SET_MOUSE_FLIGHT", Kind.TOGGLE, []],
			[&"controls", &"mouse_sensitivity", "SET_MOUSE_SENSITIVITY", Kind.SLIDER, [0.5, 2.0, 0.05]],
			[&"controls", &"mouse_inverted", "SET_MOUSE_INVERTED", Kind.TOGGLE, []],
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
## Rows without effect while the slim version flies without helpers (M8-85).
const FLIGHT_AIDS: Array[StringName] = [&"flight_assist", &"ground_assist"]
## Display text of choice values that are not numbers (translation keys).
const CHOICE_TEXT: Dictionary = {
	&"auto": "SET_VALUE_AUTO",
	&"low": "SET_VALUE_LOW",
	&"medium": "SET_VALUE_MEDIUM",
	&"high": "SET_VALUE_HIGH",
	&"behind": "SET_VALUE_BEHIND",
	&"above": "SET_VALUE_ABOVE",
	&"pilot": "SET_VALUE_PILOT",
	&"stick": "SET_VALUE_STICK",
	&"gamepad": "SET_VALUE_GAMEPAD",
	&"axis_3": "SET_VALUE_AXIS_3",
	&"axis_4": "SET_VALUE_AXIS_4",
	&"off": "SET_VALUE_OFF",
	&"on": "SET_VALUE_ON",
	&"manual": "SET_VALUE_MANUAL",
}
## Rows for a mouse and a flight stick, which phones and tablets do not have.
const COMPUTER_ONLY: Array[StringName] = [
	&"joystick_layout", &"joystick_throttle", &"mouse_flight", &"mouse_sensitivity", &"mouse_inverted"
]
const ROW_HEIGHT: float = 84.0
## Pictogram of each tab, in the order of TABS.
const TAB_ICONS: Array[String] = ["icon_pad", "icon_monitor", "icon_sound", "icon_globe", "icon_access"]
## Values that count from the lower end of their range (the response exponent has no meaning as a percentage).
const RANGE_VALUES: Array[StringName] = [&"gamepad_response_exponent"]
const CAPTION_WIDTH: float = 290.0
const VALUE_WIDTH: float = 74.0

var store: Node
var tabs: TabContainer
var back_button: Button
## M8-06: copies `Diagnostics` report to the clipboard; `diagnostics_note` confirms it.
var diagnostics_button: Button
var diagnostics_note: Label
## "section/key" -> label with the value of a slider.
var values: Dictionary[String, Label] = {}
## "section/key" -> the control bound to it.
var controls: Dictionary[String, Control] = {}

var _compact: bool = false


func _init(p_store: Node = null) -> void:
	store = p_store


func _ready() -> void:
	if store == null:
		store = Settings
	name = "SettingsPanel"
	# Fits next to the menu art on a 20:9 phone after UiScale (M6-08).
	custom_minimum_size = Vector2(800, 0)
	theme_type_variation = UiDialogTheme.SETTINGS_PANEL
	_compact = UiScreenTheme.is_compact(get_viewport_rect().size)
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
			elif row[1] == &"flight_assist" and SlimBuild.has_new_flight():
				var levels: Array = row.duplicate()
				levels[4] = [&"auto", FlightAssist.ON, FlightAssist.OFF, FlightAssist.BY_HAND]
				out.append(levels)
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
			slider.queue_redraw()
			_show_value(section, key, slider)
		else:
			var choice: OptionButton = control
			var options: Array = row[4]
			choice.select(maxi(options.find(value), 0))


func focus_first() -> void:
	tabs.get_tab_bar().grab_focus(true)


func close() -> void:
	closed.emit()


## Puts the local diagnostic report (ADR-011: nothing is sent anywhere) on the clipboard.
func copy_diagnostics() -> String:
	var tier: String = str(Quality.setting_name(Quality.current_tier()))
	var text: String = Diagnostics.copy_report(tier)
	diagnostics_note.visible = true
	return text


func _build() -> void:
	var box: VBoxContainer = UiKit.vbox(UiScreenTheme.small(UiDialogTheme.PAGE, _compact))
	add_child(box)
	tabs = TabContainer.new()
	tabs.name = "Tabs"
	tabs.theme_type_variation = UiScreenTheme.small(UiDialogTheme.TABS, _compact)
	tabs.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	tabs.tab_alignment = TabBar.ALIGNMENT_CENTER
	# On phones short tabs keep Back on the screen; on large screens it stays in one place.
	tabs.custom_minimum_size = Vector2(0, 0 if _compact else 560)
	box.add_child(tabs)
	for tab: Array in TABS:
		var title: String = tab[0]
		var page: VBoxContainer = UiKit.vbox(UiScreenTheme.small(UiDialogTheme.PAGE, _compact))
		page.name = title
		tabs.add_child(page)
		var index: int = tabs.get_tab_count() - 1
		# Titles, labels and items hold translation keys: they follow a language change at once.
		tabs.set_tab_title(index, title)
		tabs.set_tab_icon(index, UiScreenTheme.picture(TAB_ICONS[index]))
		var rows: Array = tab[1]
		for row: Array in rows:
			var line: Control = _row(_filled(row))
			page.add_child(line)
			var is_touch: bool = OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--touch")
			var has_effect: bool = SlimBuild.has_flight_aids() or not row[1] in FLIGHT_AIDS
			line.visible = has_effect and not (is_touch and row[1] in COMPUTER_ONLY)
	var footer: HBoxContainer = UiKit.hbox()
	box.add_child(footer)
	back_button = DialogButton.make("CAMPAIGN_BACK", close, UiSounds.BACK, UiDialogTheme.PAGE_BUTTON, "back")
	back_button.name = "BackButton"
	diagnostics_button = DialogButton.make(
		"SET_COPY_DIAGNOSTICS", copy_diagnostics, UiSounds.TAP, UiDialogTheme.SMALL_PAGE_BUTTON, "clipboard"
	)
	diagnostics_button.name = "DiagnosticsButton"
	for button: Button in [back_button, diagnostics_button]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		footer.add_child(button)
	diagnostics_note = UiScreenTheme.label(
		"SET_DIAGNOSTICS_COPIED", UiScreenTheme.small(UiDialogTheme.SETTING_VALUE, _compact)
	)
	diagnostics_note.name = "DiagnosticsNote"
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
			if key == &"flight_view":
				options = options.filter(func(view: StringName) -> bool: return FlightView.offered().has(view))
			control = _choice(section, key, text, options)
	control.name = String(key)
	control.custom_minimum_size.y = UiKit.TOUCH_TARGET if _compact or kind == Kind.SLIDER else ROW_HEIGHT
	controls[path_of(section, key)] = control
	if kind != Kind.SLIDER:
		return control
	var line: HBoxContainer = UiKit.hbox(UiDialogTheme.ROW)
	var label: Label = UiScreenTheme.label(text, UiScreenTheme.small(UiDialogTheme.SETTING, _compact))
	label.custom_minimum_size.x = CAPTION_WIDTH
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.size_flags_stretch_ratio = 1.4
	line.add_child(control)
	var amount: Label = UiKit.label("", UiScreenTheme.small(UiDialogTheme.SETTING_VALUE, _compact))
	amount.name = "Value"
	amount.custom_minimum_size.x = VALUE_WIDTH
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	amount.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	line.add_child(amount)
	values[path_of(section, key)] = amount
	var box: PanelContainer = PanelContainer.new()
	box.theme_type_variation = UiScreenTheme.small(UiDialogTheme.SETTING_BOX, _compact)
	box.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	box.add_child(line)
	return box


## Percentage of a slider's value, or of its range for RANGE_VALUES.
static func percent(key: StringName, slider: Range) -> String:
	var share: float = slider.get_as_ratio() if key in RANGE_VALUES else slider.value
	return "%d%%" % roundi(share * 100.0)


func _show_value(section: StringName, key: StringName, slider: Range) -> void:
	values[path_of(section, key)].text = percent(key, slider)


func _toggle(section: StringName, key: StringName, text: String) -> CheckButton:
	var toggle: SwitchButton = SwitchButton.make(text, UiDialogTheme.SETTING_SWITCH)
	toggle.toggled.connect(func(on: bool) -> void: _write(section, key, on))
	return toggle


func _slider(section: StringName, key: StringName, range_def: Array) -> HSlider:
	var slider: TickSlider = TickSlider.new()
	slider.min_value = range_def[0]
	slider.max_value = range_def[1]
	slider.step = range_def[2]
	slider.value_changed.connect(func(v: float) -> void: _write(section, key, v))
	slider.value_changed.connect(func(_v: float) -> void: _show_value(section, key, slider))
	return slider


func _choice(section: StringName, key: StringName, text: String, options: Array) -> OptionButton:
	var choice: ChoiceRow = ChoiceRow.new(text, _compact)
	for option: Variant in options:
		var tag: String = str(option)
		if section == &"general" and key == &"language" and Localization.has_locale(tag):
			# A language is always shown by its native name, never translated.
			choice.add_item(Localization.display_name(tag))
			choice.set_item_auto_translate_mode(choice.item_count - 1, Node.AUTO_TRANSLATE_MODE_DISABLED)
		elif key == &"flight_assist" and SlimBuild.has_new_flight() and FlightAssist.LEVEL_NAMES.has(option):
			choice.add_item(FlightAssist.LEVEL_NAMES[option])
		else:
			var item: String = CHOICE_TEXT.get(option, tag)
			choice.add_item(item)
	choice.item_selected.connect(func(index: int) -> void: _write(section, key, options[index]))
	return choice


func _write(section: StringName, key: StringName, value: Variant) -> void:
	UiSounds.play(UiSounds.TOGGLE)
	store.call("set_value", section, key, value)
