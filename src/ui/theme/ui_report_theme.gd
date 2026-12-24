# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Theme part of the dogfight setup, the campaign report and the aircraft swap (M8-20, docs/assets/14-ui.md §2),
## rebuilt from the owner's pictures: frames cut out by `tools/gen_finale_art.py`. `UiTheme.build()` calls `build()`.
class_name UiReportTheme
extends RefCounted

const CYAN_GREY: Color = Color(0.56, 0.68, 0.75, 1.0)

# Labels; `UiScreenTheme.small()` gives the variation for phones.
const SETUP_TITLE: StringName = &"SetupTitleLabel"
## Titles of more than SETUP_TITLE_LETTERS letters.
const SETUP_TITLE_LONG: StringName = &"SetupLongTitleLabel"
const SETUP_TITLE_LETTERS: int = 9
const SETUP_NAME: StringName = &"SetupNameLabel"
const SETUP_WORD: StringName = &"SetupWordLabel"
const SETUP_NUMBER: StringName = &"SetupNumberLabel"
const EPILOGUE: StringName = &"ReportEpilogueLabel"
const HEADING: StringName = &"ReportHeadingLabel"
const LINE: StringName = &"ReportLineLabel"
const TAB_LINE: StringName = &"ReportTabLabel"
const ROLE: StringName = &"ReportRoleLabel"
const NAME: StringName = &"ReportNameLabel"
## Long lines of the asset list.
const ASSET: StringName = &"ReportAssetLabel"
const RIGHTS: StringName = &"ReportRightsLabel"

const SETUP_ROW: StringName = &"SetupRowPanel"
const SETUP_VALUE: StringName = &"SetupValuePanel"
## Steppers with the value between them.
const STEPS: StringName = &"SetupStepsRow"
## Room between the brackets of the aircraft swap and its rows.
const TARGET: StringName = &"TargetFrameMargin"
const REPORT_BOX: StringName = &"ReportBoxPanel"
## Lines on the two plates under the report.
const PLATE_TEXT: StringName = &"ReportPlateColumn"
const GAME_PLATE: StringName = &"ReportGamePanel"
const ROLE_PLATE: StringName = &"ReportRolePanel"

const STEPPER: StringName = &"SetupStepper"
const SWAP_ROW: StringName = &"SwapRowButton"

## Label variation -> [font key, size, colour, size on phones].
const LABELS: Dictionary[StringName, Array] = {
	SETUP_TITLE: [&"menu_heading", 82, Color(0.88, 0.83, 0.74, 1.0), 50],
	SETUP_TITLE_LONG: [&"menu_heading", 58, Color(0.88, 0.83, 0.74, 1.0), 42],
	SETUP_NAME: [&"screen_body", 30, UiScreenTheme.LIGHT, 24],
	SETUP_WORD: [&"menu", 31, UiScreenTheme.LIGHT, 23],
	SETUP_NUMBER: [&"menu", 46, Color(0.97, 0.98, 1.0, 1.0), 34],
	EPILOGUE: [&"screen_body", 31, UiScreenTheme.LIGHT, 23],
	HEADING: [&"menu_heading", 38, UiScreenTheme.GOLD, 28],
	LINE: [&"screen_body", 27, UiScreenTheme.BODY, 21],
	TAB_LINE: [&"screen_body", 23, CYAN_GREY, 18],
	ROLE: [&"screen_body", 22, CYAN_GREY, 18],
	NAME: [&"menu", 29, UiScreenTheme.LIGHT, 22],
	ASSET: [&"screen_body", 18, UiScreenTheme.LIGHT, 16],
	RIGHTS: [&"screen_body", 20, CYAN_GREY, 17],
}
## Container variation -> [picture, left, top, right, bottom border in picture pixels (rim included), horizontal and
## vertical content margin in units].
const PANELS: Dictionary[StringName, Array] = {
	SETUP_ROW: ["setup_row", 180, 76, 120, 76, 28, 6],
	REPORT_BOX: ["report_box", 300, 160, 300, 160, 62, 46],
	GAME_PLATE: ["game_plate", 106, 60, 106, 60, 30, 20],
	ROLE_PLATE: ["role_plate", 40, 40, 40, 40, 14, 10],
}
const RIM: float = 10.0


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
		for compact: bool in [false, true]:
			_panel(theme, variation, compact)
	theme.set_type_variation(SETUP_VALUE, &"PanelContainer")
	var value: StyleBoxFlat = StyleBoxFlat.new()
	value.bg_color = Color(0.03, 0.055, 0.085, 0.5)
	value.border_color = Color(0.25, 0.45, 0.56, 0.7)
	value.border_width_top = 2
	value.border_width_bottom = 2
	value.resource_scene_unique_id = "setup_value_panel"
	theme.set_stylebox(&"panel", SETUP_VALUE, value)
	theme.set_type_variation(STEPS, &"HBoxContainer")
	theme.set_constant(&"separation", STEPS, 8)
	theme.set_type_variation(PLATE_TEXT, &"VBoxContainer")
	theme.set_constant(&"separation", PLATE_TEXT, 0)
	theme.set_type_variation(TARGET, &"MarginContainer")
	for side: StringName in [&"margin_left", &"margin_right"]:
		theme.set_constant(side, TARGET, 16)
	for side: StringName in [&"margin_top", &"margin_bottom"]:
		theme.set_constant(side, TARGET, 26)
	_stepper(theme)
	_swap_row(theme, fonts)


static func _panel(theme: Theme, variation: StringName, compact: bool) -> void:
	var spec: Array = PANELS[variation]
	var type: StringName = UiScreenTheme.small(variation, compact)
	var art: String = spec[0]
	var box: FrameStyleBox = _frame(type, art, UiWindowTheme.COMPACT_SCALE if compact else UiDialogTheme.PAGE_SCALE)
	box.border_left = spec[1]
	box.border_top = spec[2]
	box.border_right = spec[3]
	box.border_bottom = spec[4]
	var share: float = 0.6 if compact else 1.0
	var horizontal: float = spec[5]
	var vertical: float = spec[6]
	UiScreenTheme.set_margins(box, horizontal * share, vertical * share)
	theme.set_type_variation(type, &"PanelContainer")
	theme.set_stylebox(&"panel", type, box)


static func _frame(id: String, art: String, scale: float) -> FrameStyleBox:
	var box: FrameStyleBox = FrameStyleBox.new()
	box.texture = UiScreenTheme.picture(art)
	box.units_per_pixel = scale
	box.rim = RIM
	box.resource_scene_unique_id = id.to_snake_case()
	return box


## The button draws its own picture (`SetupStepper`); the theme only shows the focus.
static func _stepper(theme: Theme) -> void:
	theme.set_type_variation(STEPPER, &"Button")
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		var none: StyleBoxEmpty = StyleBoxEmpty.new()
		none.resource_scene_unique_id = "setup_stepper_%s" % state
		theme.set_stylebox(state, STEPPER, none)
	theme.set_stylebox(&"focus", STEPPER, UiScreenTheme.focus_ring(STEPPER))


static func _swap_row(theme: Theme, fonts: Dictionary[StringName, Font]) -> void:
	theme.set_type_variation(SWAP_ROW, &"Button")
	theme.set_font(&"font", SWAP_ROW, fonts[&"menu"])
	theme.set_font_size(&"font_size", SWAP_ROW, 29)
	for name: StringName in [&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color"]:
		theme.set_color(name, SWAP_ROW, UiScreenTheme.LIGHT)
	for state: StringName in UiScreenTheme.BUTTON_TINTS:
		var box: FrameStyleBox = _frame("%s_%s" % [SWAP_ROW, state], "swap_row", UiDialogTheme.PAGE_SCALE)
		box.border_left = 114.0
		box.border_right = 138.0
		box.border_top = 54.0
		box.border_bottom = 54.0
		box.tint = UiScreenTheme.BUTTON_TINTS[state]
		UiScreenTheme.set_margins(box, 0.0, 6.0)
		box.content_margin_left = 96.0
		box.content_margin_right = 64.0
		theme.set_stylebox(state, SWAP_ROW, box)
	theme.set_stylebox(&"focus", SWAP_ROW, UiScreenTheme.focus_ring(SWAP_ROW))
