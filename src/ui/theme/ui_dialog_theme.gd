# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Theme part of the pause menu, results, cinematics, help, credits and settings (M8-17, docs/assets/14-ui.md
## §2), rebuilt from the owner's pictures: frames cut out by `tools/gen_dialog_art.py`, Rajdhani Bold titles and
## Roboto text. `UiTheme.build()` calls `build()`.
class_name UiDialogTheme
extends RefCounted

## Viewport units per picture pixel: the pictures of 1512 and of 1460 pixels stand for 1080 units.
const SCALE: float = 1080.0 / 1512.0
const PAGE_SCALE: float = 1080.0 / 1460.0

const GOLD: Color = Color(0.96, 0.8, 0.5, 1.0)
const CYAN: Color = Color(0.37, 0.82, 0.95, 1.0)
const STEEL_LINE: Color = Color(0.33, 0.5, 0.6, 0.9)

# Labels; `UiScreenTheme.small()` gives the variation for phones.
const TITLE: StringName = &"DialogTitleLabel"
const SUBTITLE: StringName = &"DialogSubtitleLabel"
const TAB_TEXT: StringName = &"DialogTabLabel"
const TEXT: StringName = &"DialogTextLabel"
const REASON: StringName = &"DialogReasonLabel"
const STAT: StringName = &"DialogStatLabel"
const STAT_VALUE: StringName = &"DialogStatValueLabel"
const CREDITS: StringName = &"DialogCreditsLabel"
const WARNING: StringName = &"DialogWarningLabel"
const PLAY: StringName = &"DialogPlayLabel"
const ARCHIVE: StringName = &"DialogArchiveLabel"
const PAGE_TITLE: StringName = &"PageTitleLabel"
const PAGE_SUBTITLE: StringName = &"PageSubtitleLabel"
const INFO: StringName = &"PageInfoLabel"
const ROLE: StringName = &"PageRoleLabel"
const AUTHOR: StringName = &"PageAuthorLabel"
const WORK: StringName = &"PageWorkLabel"
const RIGHTS: StringName = &"PageRightsLabel"
const SETTING: StringName = &"SettingLabel"
const SETTING_VALUE: StringName = &"SettingValueLabel"
## Text of a help panel, with its bold first word.
const HELP_TEXT: StringName = &"HelpText"

# Buttons.
const GOLD_ROW: StringName = &"DialogGoldButton"
const STEEL_ROW: StringName = &"DialogSteelButton"
const DANGER_ROW: StringName = &"DialogDangerButton"
const NEXT_BUTTON: StringName = &"DialogNextButton"
const PLAIN_BUTTON: StringName = &"DialogPlainButton"
const FILM: StringName = &"FilmButton"
const FILM_ON: StringName = &"FilmChosenButton"
const PAGE_BUTTON: StringName = &"PageButton"
## Page button with room for a long text.
const SMALL_PAGE_BUTTON: StringName = &"PageSmallButton"
const SWITCH: StringName = &"DialogSwitch"
const SETTING_SWITCH: StringName = &"SettingSwitch"
const CHOICE: StringName = &"SettingChoice"
const SLIDER: StringName = &"TickSlider"

# Containers.
const BOX: StringName = &"DialogBox"
const REASON_BOX: StringName = &"DialogReasonBox"
const STATS_BOX: StringName = &"DialogStatsBox"
const CREDITS_BOX: StringName = &"DialogCreditsBox"
const PILL: StringName = &"DialogPill"
const INFO_STRIP: StringName = &"PageInfoStrip"
const HELP_BOX: StringName = &"PageHelpBox"
const ABOUT_BOX: StringName = &"PageAboutBox"
const SETTING_BOX: StringName = &"SettingBox"
const SETTINGS_PANEL: StringName = &"SettingsColumnPanel"
const TABS: StringName = &"SettingsTabs"
const COLUMN: StringName = &"DialogColumn"
const PAGE: StringName = &"PageColumn"
const ABOUT: StringName = &"PageAboutColumn"
const HEADER_ROW: StringName = &"PageHeaderRow"
const ROW: StringName = &"DialogRow"
## Caption over the volume slider; the slider's touch target reaches under it.
const VOLUME: StringName = &"DialogVolumeBox"
## Lets the credits plate sit on the lower edge of the box above it.
const OVERLAP: StringName = &"DialogOverlap"

## Label variation -> [font key, size, colour, size on phones].
const LABELS: Dictionary[StringName, Array] = {
	TITLE: [&"menu_heading", 56, UiScreenTheme.GOLD, 38],
	SUBTITLE: [&"screen_body", 23, UiScreenTheme.GOLD, 18],
	TAB_TEXT: [&"screen_body", 16, Color(0.62, 0.79, 0.88, 1.0), 16],
	TEXT: [&"screen_body", 27, UiScreenTheme.BODY, 22],
	REASON: [&"menu", 28, UiScreenTheme.LIGHT, 22],
	STAT: [&"screen_body", 27, Color(0.66, 0.74, 0.78, 1.0), 22],
	STAT_VALUE: [&"menu", 28, UiScreenTheme.LIGHT, 22],
	CREDITS: [&"menu", 30, GOLD, 24],
	WARNING: [&"menu", 24, UiTheme.DANGER, 20],
	PLAY: [&"menu", 19, GOLD, 18],
	ARCHIVE: [&"menu", 21, Color(0.72, 0.78, 0.8, 1.0), 20],
	PAGE_TITLE: [&"menu_heading", 78, UiScreenTheme.GOLD, 48],
	PAGE_SUBTITLE: [&"screen_body", 28, Color(0.64, 0.72, 0.77, 1.0), 21],
	INFO: [&"screen_body", 22, GOLD, 21],
	ROLE: [&"menu_heading", 48, Color(0.85, 0.65, 0.38, 1.0), 34],
	AUTHOR: [&"menu", 62, Color(0.93, 0.85, 0.7, 1.0), 42],
	WORK: [&"screen_body", 25, Color(0.7, 0.75, 0.76, 1.0), 21],
	RIGHTS: [&"screen_body", 28, UiScreenTheme.LIGHT, 21],
	SETTING: [&"menu", 25, UiScreenTheme.LIGHT, 23],
	SETTING_VALUE: [&"screen_body", 24, UiScreenTheme.BODY, 22],
}
## Container variation -> [picture, left, top, right, bottom border in picture pixels (rim included), rim,
## units per pixel, horizontal and vertical content margin in units].
const PANELS: Dictionary[StringName, Array] = {
	BOX: ["row_steel", 114, 54, 114, 54, 10, SCALE, 36, 8],
	REASON_BOX: ["strip_gold", 98, 48, 106, 48, 10, SCALE, 18, 4],
	STATS_BOX: ["stats_box", 98, 56, 98, 56, 10, SCALE, 20, 12],
	CREDITS_BOX: ["credits_plate", 42, 44, 42, 44, 10, SCALE, 26, 6],
	INFO_STRIP: ["info_strip", 100, 20, 140, 20, 0, PAGE_SCALE, 10, 8],
	HELP_BOX: ["row_panel", 120, 54, 120, 54, 10, PAGE_SCALE, 26, 16],
	ABOUT_BOX: ["about_panel", 202, 224, 202, 224, 10, SCALE, 54, 62],
	SETTING_BOX: ["row_panel", 120, 54, 120, 54, 10, PAGE_SCALE, 36, 2],
}
## Button variation -> [picture, left, right, vertical border, rim, units per pixel, text size, text colour,
## left and right content margin].
const BUTTONS: Dictionary[StringName, Array] = {
	GOLD_ROW: ["row_gold", 126, 126, 66, 22, SCALE, 29, GOLD, 80, 80],
	STEEL_ROW: ["row_steel", 114, 114, 54, 10, SCALE, 29, UiTheme.MENU_TEXT, 80, 80],
	DANGER_ROW: ["row_danger", 114, 114, 54, 10, SCALE, 29, UiTheme.MENU_TEXT, 80, 80],
	NEXT_BUTTON: ["button_next", 120, 120, 66, 22, SCALE, 29, GOLD, 74, 62],
	PLAIN_BUTTON: ["film_steel", 134, 100, 54, 10, SCALE, 29, UiTheme.MENU_TEXT, 62, 24],
	FILM: ["film_steel", 134, 100, 54, 10, SCALE, 29, UiTheme.MENU_TEXT, 98, 214],
	FILM_ON: ["film_gold", 146, 134, 66, 22, SCALE, 29, GOLD, 98, 214],
	PAGE_BUTTON: ["row_panel", 120, 120, 54, 10, PAGE_SCALE, 31, UiTheme.MENU_TEXT, 80, 80],
	SMALL_PAGE_BUTTON: ["row_panel", 120, 120, 54, 10, PAGE_SCALE, 27, UiTheme.MENU_TEXT, 78, 20],
	SWITCH: ["row_steel", 114, 114, 54, 10, SCALE, 28, UiTheme.MENU_TEXT, 36, 32],
	SETTING_SWITCH: ["row_panel", 120, 120, 54, 10, PAGE_SCALE, 28, UiTheme.MENU_TEXT, 60, 40],
	CHOICE: ["row_panel", 120, 120, 54, 10, PAGE_SCALE, 25, CYAN, 380, 52],
}
const SWITCHES: Array[StringName] = [SWITCH, SETTING_SWITCH]


static func build(theme: Theme, fonts: Dictionary[StringName, Font]) -> void:
	for variation: StringName in LABELS:
		var spec: Array = LABELS[variation]
		for compact: bool in [false, true]:
			var type: StringName = UiScreenTheme.small(variation, compact)
			var font: StringName = spec[0]
			var size: int = spec[3] if compact else spec[1]
			var color: Color = spec[2]
			theme.set_type_variation(type, &"Label")
			theme.set_font(&"font", type, fonts[font])
			theme.set_font_size(&"font_size", type, size)
			theme.set_color(&"font_color", type, color)
			theme.set_color(&"font_shadow_color", type, Color(0, 0, 0, 0.6))
			theme.set_constant(&"shadow_offset_x", type, 0)
			theme.set_constant(&"shadow_offset_y", type, 2)
	for variation: StringName in PANELS:
		_panel(theme, variation)
	_buttons(theme, fonts)
	_help_text(theme, fonts)
	_slider(theme)
	_tabs(theme, fonts)
	_containers(theme)


static func _panel(theme: Theme, variation: StringName) -> void:
	var spec: Array = PANELS[variation]
	for compact: bool in [false, true]:
		var type: StringName = UiScreenTheme.small(variation, compact)
		var art: String = spec[0]
		var rim: float = spec[5]
		var scale: float = spec[6]
		var box: FrameStyleBox = _frame(type, art, rim, scale)
		box.border_left = spec[1]
		box.border_top = spec[2]
		box.border_right = spec[3]
		box.border_bottom = spec[4]
		var share: float = 0.6 if compact else 1.0
		var horizontal: float = spec[7]
		var vertical: float = spec[8]
		UiScreenTheme.set_margins(box, horizontal * share, vertical * share)
		if compact and variation == ABOUT_BOX:
			box.units_per_pixel = 0.45
			UiScreenTheme.set_margins(box, 32.0, 18.0)
		theme.set_type_variation(type, &"PanelContainer")
		theme.set_stylebox(&"panel", type, box)


static func _frame(id: String, art: String, rim: float, scale: float) -> FrameStyleBox:
	var box: FrameStyleBox = FrameStyleBox.new()
	box.texture = UiScreenTheme.picture(art)
	box.units_per_pixel = scale
	box.rim = rim
	box.resource_scene_unique_id = id.to_snake_case()
	return box


static func _buttons(theme: Theme, fonts: Dictionary[StringName, Font]) -> void:
	for variation: StringName in BUTTONS:
		var spec: Array = BUTTONS[variation]
		var art: String = spec[0]
		var rim: float = spec[4]
		var scale: float = spec[5]
		var base: StringName = &"Button"
		if variation in SWITCHES:
			base = &"CheckButton"
		elif variation == CHOICE:
			base = &"OptionButton"
		var size: int = spec[6]
		var color: Color = spec[7]
		theme.set_type_variation(variation, base)
		theme.set_font(&"font", variation, fonts[&"menu"])
		theme.set_font_size(&"font_size", variation, size)
		for name: StringName in [
			&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color", &"font_hover_pressed_color"
		]:
			theme.set_color(name, variation, color)
		theme.set_color(&"font_disabled_color", variation, UiScreenTheme.DIM)
		for state: StringName in UiScreenTheme.BUTTON_TINTS:
			var box: FrameStyleBox = _frame("%s_%s" % [variation, state], art, rim, scale)
			box.border_left = spec[1]
			box.border_right = spec[2]
			box.border_top = spec[3]
			box.border_bottom = spec[3]
			box.tint = UiScreenTheme.BUTTON_TINTS[state]
			# A switch shows its state itself.
			if variation in SWITCHES and state in [&"pressed", &"hover_pressed"]:
				box.tint = UiScreenTheme.BUTTON_TINTS[&"normal" if state == &"pressed" else &"hover"]
			UiScreenTheme.set_margins(box, 0.0, 6.0)
			box.content_margin_left = spec[8]
			box.content_margin_right = spec[9]
			theme.set_stylebox(state, variation, box)
		theme.set_stylebox(&"focus", variation, UiScreenTheme.focus_ring(variation))
	# The chosen film is golden already; a second frame would hide its light.
	var none: StyleBoxEmpty = StyleBoxEmpty.new()
	none.resource_scene_unique_id = "film_chosen_focus"
	theme.set_stylebox(&"focus", FILM_ON, none)
	theme.set_constant(&"arrow_margin", CHOICE, 20)
	var gap: Texture2D = UiScreenTheme.picture("switch_gap")
	for variation: StringName in SWITCHES:
		for icon: String in ["checked", "unchecked"]:
			for suffix: String in ["", "_disabled", "_mirrored", "_disabled_mirrored"]:
				theme.set_icon(StringName(icon + suffix), variation, gap)


static func _help_text(theme: Theme, fonts: Dictionary[StringName, Font]) -> void:
	for compact: bool in [false, true]:
		var type: StringName = UiScreenTheme.small(HELP_TEXT, compact)
		var size: int = 21 if compact else 23
		theme.set_type_variation(type, &"RichTextLabel")
		theme.set_font(&"normal_font", type, fonts[&"screen_body"])
		theme.set_font(&"bold_font", type, fonts[&"menu"])
		theme.set_font_size(&"normal_font_size", type, size)
		theme.set_font_size(&"bold_font_size", type, size)
		theme.set_color(&"default_color", type, UiScreenTheme.LIGHT)
		theme.set_constant(&"line_separation", type, -2)


## Groove and light of a TickSlider, which draws the ticks and the knob itself.
static func _slider(theme: Theme) -> void:
	theme.set_type_variation(SLIDER, &"HSlider")
	var groove: StyleBoxFlat = _flat("tick_slider_groove", Color(0.03, 0.05, 0.075, 0.95), STEEL_LINE, 2, 9)
	groove.content_margin_top = 8.0
	groove.content_margin_bottom = 8.0
	theme.set_stylebox(&"slider", SLIDER, groove)
	for area: StringName in [&"grabber_area", &"grabber_area_highlight"]:
		var light: StyleBoxFlat = _flat("tick_slider_%s" % area, CYAN, Color(0.03, 0.05, 0.075, 0.95), 3, 9)
		if area == &"grabber_area_highlight":
			light.bg_color = CYAN.lightened(0.2)
		light.content_margin_top = 8.0
		light.content_margin_bottom = 8.0
		theme.set_stylebox(area, SLIDER, light)
	var gap: Texture2D = UiScreenTheme.picture("slider_gap")
	for icon: StringName in [&"grabber", &"grabber_highlight", &"grabber_disabled"]:
		theme.set_icon(icon, SLIDER, gap)
	var focus: StyleBoxFlat = _flat("tick_slider_focus", Color(0, 0, 0, 0), UiTheme.OBJECTIVE, 3, 12)
	focus.draw_center = false
	focus.set_expand_margin_all(6)
	theme.set_stylebox(&"focus", SLIDER, focus)


static func _tabs(theme: Theme, fonts: Dictionary[StringName, Font]) -> void:
	for compact: bool in [false, true]:
		var type: StringName = UiScreenTheme.small(TABS, compact)
		var side: float = 8.0 if compact else 11.0
		theme.set_type_variation(type, &"TabContainer")
		theme.set_font(&"font", type, fonts[&"menu"])
		theme.set_font_size(&"font_size", type, 19 if compact else 21)
		theme.set_constant(&"icon_max_width", type, 28)
		theme.set_constant(&"icon_separation", type, 7)
		theme.set_constant(&"tab_separation", type, 6)
		theme.set_constant(&"side_margin", type, 0)
		for kind: String in ["font", "icon"]:
			theme.set_color(StringName("%s_selected_color" % kind), type, Color(0.94, 0.98, 1.0, 1.0))
			theme.set_color(StringName("%s_unselected_color" % kind), type, Color(0.58, 0.67, 0.72, 1.0))
			theme.set_color(StringName("%s_hovered_color" % kind), type, UiScreenTheme.LIGHT)
		for state: StringName in [&"tab_selected", &"tab_unselected", &"tab_hovered"]:
			var chosen: bool = state == &"tab_selected"
			var box: FrameStyleBox = _frame("%s_%s" % [type, state], "tab_on" if chosen else "tab", 0.0, PAGE_SCALE)
			box.border_left = 14.0
			box.border_right = 14.0
			box.border_top = 20.0
			box.border_bottom = 12.0
			UiScreenTheme.set_margins(box, side, 16.0)
			if state == &"tab_hovered":
				box.tint = UiScreenTheme.BUTTON_TINTS[&"hover"]
			theme.set_stylebox(state, type, box)
		var focus: StyleBoxFlat = _flat("%s_focus" % type, Color(0, 0, 0, 0), UiTheme.OBJECTIVE, 3, 8)
		focus.draw_center = false
		theme.set_stylebox(&"tab_focus", type, focus)
		var page: StyleBoxFlat = _flat("%s_page" % type, Color(0, 0, 0, 0), STEEL_LINE, 0, 0)
		page.border_width_top = 2
		page.content_margin_top = 10.0 if compact else 18.0
		theme.set_stylebox(&"panel", type, page)


static func _containers(theme: Theme) -> void:
	theme.set_type_variation(PILL, &"PanelContainer")
	var pill: StyleBoxFlat = _flat("dialog_pill", Color(0.1, 0.08, 0.03, 0.55), Color(GOLD, 0.8), 2, 6)
	UiScreenTheme.set_margins(pill, 12.0, 5.0)
	theme.set_stylebox(&"panel", PILL, pill)
	theme.set_type_variation(SETTINGS_PANEL, &"PanelContainer")
	var column: StyleBoxFlat = _flat("settings_column_panel", Color(0.03, 0.055, 0.075, 0.55), STEEL_LINE, 0, 0)
	column.border_width_left = 2
	column.border_width_right = 2
	UiScreenTheme.set_margins(column, 20.0, 14.0)
	theme.set_stylebox(&"panel", SETTINGS_PANEL, column)
	for spec: Array in [[COLUMN, 13, 8], [PAGE, 12, 4], [ABOUT, 20, 0]]:
		for compact: bool in [false, true]:
			var column_type: StringName = spec[0]
			var type: StringName = UiScreenTheme.small(column_type, compact)
			theme.set_type_variation(type, &"VBoxContainer")
			var separation: int = spec[2] if compact else spec[1]
			theme.set_constant(&"separation", type, separation)
	for spec: Array in [[VOLUME, -14], [OVERLAP, -30]]:
		var type: StringName = spec[0]
		var separation: int = spec[1]
		theme.set_type_variation(type, &"VBoxContainer")
		theme.set_constant(&"separation", type, separation)
	theme.set_type_variation(HEADER_ROW, &"HBoxContainer")
	theme.set_constant(&"separation", HEADER_ROW, 22)
	theme.set_type_variation(ROW, &"HBoxContainer")
	theme.set_constant(&"separation", ROW, 16)


static func _flat(id: String, fill: Color, border: Color, width: int, radius: int) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(width)
	box.set_corner_radius_all(radius)
	box.anti_aliasing = true
	box.resource_scene_unique_id = id.to_snake_case()
	return box
