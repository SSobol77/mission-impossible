# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Theme part of the Multiplayer windows and the save slots (M8-15, docs/assets/14-ui.md §2), rebuilt from
## the owner's pictures: frames cut out by `tools/gen_window_art.py`, Rajdhani Bold titles, Roboto text and
## Saira Stencil for the room code. `UiTheme.build()` calls `build()`; `MenuWindow` and `SlotCard` use it.
class_name UiWindowTheme
extends RefCounted

## Viewport units per picture pixel: the pictures are 1460 pixels tall and stand for 1080 units. Phones
## show frames smaller, because buttons keep 48 dp.
const SCALE: float = 1080.0 / 1460.0
const COMPACT_SCALE: float = 0.5
## The save slots come from a picture of 1414 pixels.
const CARD_SCALE: float = 1080.0 / 1414.0

const CYAN: Color = Color(0.36, 0.82, 0.95, 1.0)
const GREY: Color = Color(0.57, 0.66, 0.7, 1.0)

# Labels; `UiScreenTheme.small()` gives the variation for phones.
const TITLE: StringName = &"WindowTitleLabel"
const TITLE_LONG: StringName = &"WindowLongTitleLabel"
const TITLE_LONGEST: StringName = &"WindowLongestTitleLabel"
const TEXT: StringName = &"WindowTextLabel"
const STATUS: StringName = &"WindowStatusLabel"
const CAPTION: StringName = &"WindowCaptionLabel"
const PLATE: StringName = &"WindowPlateLabel"
const PLATE_NAME: StringName = &"WindowPlateNameLabel"
const CODE_CAPTION: StringName = &"WindowCodeCaptionLabel"
const CODE_WRONG: StringName = &"WindowCodeWrongLabel"
const CODE: StringName = &"WindowCodeLabel"
## Two or more address codes under each other.
const CODE_SMALL: StringName = &"WindowSmallCodeLabel"
const ENTRY: StringName = &"WindowEntryLabel"
const CARD_TITLE: StringName = &"CardTitleLabel"
const CARD_TEXT: StringName = &"CardTextLabel"
const CARD_DIM: StringName = &"CardDimLabel"
const CARD_ACTION: StringName = &"CardActionLabel"

# Containers.
const BOX: StringName = &"WindowBoxPanel"
const NAMEPLATE: StringName = &"WindowNamePlate"
const DISPLAY: StringName = &"WindowDisplayPanel"
const CODE_BRACKETS: StringName = &"WindowCodeBrackets"
const ENTRY_PANEL: StringName = &"WindowEntryPanel"
const PAGE: StringName = &"WindowPage"
## Lets the call-sign plate sit on the lower edge of the box above it.
const OVERLAP: StringName = &"WindowOverlap"
const LINK_FLOW: StringName = &"WindowLinkFlow"
## Distance of a picture from the edge of its button (maps of a duel).
const PICTURE_MARGIN: StringName = &"WindowPictureMargin"
const KEYS: StringName = &"WindowKeys"
const ACTIONS: StringName = &"WindowActions"
const CARD_BAR: StringName = &"CardProgressBar"
const CARD_ROW: StringName = &"CardRow"
const CARD_ITEM: StringName = &"CardItem"
const CARDS: StringName = &"CardColumn"

# Buttons.
const HOST_BUTTON: StringName = &"WindowHostButton"
const GOLD_BUTTON: StringName = &"WindowGoldButton"
const CONNECT_BUTTON: StringName = &"WindowConnectButton"
const BACK_BUTTON: StringName = &"WindowBackButton"
const CANCEL_BUTTON: StringName = &"WindowCancelButton"
const LINK_BUTTON: StringName = &"WindowLinkButton"
const KEY: StringName = &"WindowKeyButton"
const CARD: StringName = &"SaveCardButton"
const CARD_EMPTY: StringName = &"EmptyCardButton"

## Label variation -> [font key, size, colour, size on phones].
const LABELS: Dictionary[StringName, Array] = {
	TITLE: [&"menu_heading", 68, UiScreenTheme.GOLD, 46],
	TITLE_LONG: [&"menu_heading", 49, UiScreenTheme.GOLD, 36],
	TITLE_LONGEST: [&"menu_heading", 38, UiScreenTheme.GOLD, 28],
	TEXT: [&"screen_body", 27, UiScreenTheme.BODY, 21],
	STATUS: [&"screen_body", 24, Color(0.7, 0.78, 0.81, 1.0), 20],
	CAPTION: [&"menu", 27, GREY, 21],
	PLATE: [&"screen_body", 26, UiScreenTheme.BODY, 21],
	PLATE_NAME: [&"menu", 26, UiScreenTheme.GOLD, 21],
	CODE_CAPTION: [&"screen_body", 22, Color(0.62, 0.76, 0.81, 1.0), 19],
	CODE_WRONG: [&"screen_body", 22, UiTheme.DANGER, 19],
	CODE: [&"stencil", 114, Color(0.92, 0.95, 0.96, 1.0), 70],
	CODE_SMALL: [&"stencil", 62, Color(0.92, 0.95, 0.96, 1.0), 46],
	ENTRY: [&"menu_heading", 50, UiScreenTheme.LIGHT, 34],
	CARD_TITLE: [&"menu_heading", 38, UiScreenTheme.LIGHT, 30],
	CARD_TEXT: [&"screen_body", 19, UiScreenTheme.BODY, 18],
	CARD_DIM: [&"screen_body", 21, UiScreenTheme.DIM, 18],
	CARD_ACTION: [&"screen_body", 19, UiScreenTheme.GOLD, 17],
}
## Container variation -> [picture, horizontal border, vertical border, rim in picture pixels, horizontal
## and vertical content margin in units].
const PANELS: Dictionary[StringName, Array] = {
	BOX: ["window_box", 40, 40, 0, 30, 14],
	NAMEPLATE: ["window_nameplate", 32, 30, 10, 26, 7],
	DISPLAY: ["window_display", 78, 80, 10, 40, 16],
	ENTRY_PANEL: ["window_code", 70, 60, 10, 24, 8],
}
## Button variation -> [picture, horizontal border, vertical border, rim, text size, horizontal margin].
const BUTTONS: Dictionary[StringName, Array] = {
	HOST_BUTTON: ["button_host", 112, 60, 22, 28, 66],
	GOLD_BUTTON: ["button_join", 114, 60, 22, 28, 66],
	CONNECT_BUTTON: ["button_connect", 106, 60, 22, 28, 66],
	BACK_BUTTON: ["button_back", 90, 50, 10, 29, 28],
	CANCEL_BUTTON: ["button_cancel", 112, 60, 22, 29, 100],
	LINK_BUTTON: ["button_link", 54, 50, 10, 28, 26],
	KEY: ["key", 46, 46, 10, 43, 4],
}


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
		var spec: Array = PANELS[variation]
		for compact: bool in [false, true]:
			var type: StringName = UiScreenTheme.small(variation, compact)
			var box: FrameStyleBox = _frame(type, spec, COMPACT_SCALE if compact else SCALE)
			var share: float = 0.6 if compact else 1.0
			var horizontal: float = spec[4]
			var vertical: float = spec[5]
			UiScreenTheme.set_margins(box, horizontal * share, vertical * share)
			theme.set_type_variation(type, &"PanelContainer")
			theme.set_stylebox(&"panel", type, box)
	_buttons(theme, fonts)
	_cards(theme)
	_containers(theme)


## Frame of a window; `art` is "window", "window_tall" or "window_open". Not part of the theme file,
## because `MenuWindow` draws it at the scale it needs.
static func window_frame(art: String, scale: float) -> FrameStyleBox:
	var box: FrameStyleBox = _frame(&"window", [art, 278, 250, 10], scale)
	if art == "window_tall":
		box.border_left = 235.0
		box.border_right = 235.0
		box.border_top = 255.0
		box.border_bottom = 235.0
	return box


static func plate_frame(art: String, border: float, scale: float) -> FrameStyleBox:
	return _frame(&"plate", [art, border, 50, 10], scale)


static func _frame(id: StringName, spec: Array, scale: float) -> FrameStyleBox:
	var art: String = spec[0]
	var box: FrameStyleBox = FrameStyleBox.new()
	box.texture = UiScreenTheme.picture(art)
	box.units_per_pixel = scale
	box.border_left = spec[1]
	box.border_right = spec[1]
	box.border_top = spec[2]
	box.border_bottom = spec[2]
	box.rim = spec[3]
	box.resource_scene_unique_id = String(id).to_snake_case()
	return box


static func _buttons(theme: Theme, fonts: Dictionary[StringName, Font]) -> void:
	for variation: StringName in BUTTONS:
		var spec: Array = BUTTONS[variation]
		var size: int = spec[4]
		var margin: float = spec[5]
		theme.set_type_variation(variation, &"Button")
		theme.set_font(&"font", variation, fonts[&"menu"])
		theme.set_font_size(&"font_size", variation, size)
		theme.set_constant(&"icon_max_width", variation, 36)
		theme.set_constant(&"h_separation", variation, 10)
		for color: StringName in [
			&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color", &"font_hover_pressed_color"
		]:
			theme.set_color(color, variation, UiTheme.MENU_TEXT)
		theme.set_color(&"font_disabled_color", variation, UiScreenTheme.DIM)
		theme.set_color(&"icon_disabled_color", variation, Color(1, 1, 1, 0.5))
		for state: StringName in UiScreenTheme.BUTTON_TINTS:
			var box: FrameStyleBox = _frame("%s_%s" % [variation, state], spec, SCALE)
			box.tint = UiScreenTheme.BUTTON_TINTS[state]
			UiScreenTheme.set_margins(box, margin, 6.0)
			theme.set_stylebox(state, variation, box)
		theme.set_stylebox(&"focus", variation, UiScreenTheme.focus_ring(variation))
	# The chosen connection glows.
	for state: StringName in [&"pressed", &"hover_pressed"]:
		var chosen: FrameStyleBox = _frame("%s_%s" % [LINK_BUTTON, state], ["button_link_on", 74, 62, 22], SCALE)
		UiScreenTheme.set_margins(chosen, 26.0, 6.0)
		theme.set_stylebox(state, LINK_BUTTON, chosen)
		theme.set_color(StringName("font_%s_color" % state), LINK_BUTTON, Color(0.78, 0.94, 0.98, 1.0))
		theme.set_color(StringName("icon_%s_color" % state), LINK_BUTTON, CYAN)
	for state: String in ["normal", "hover", "focus"]:
		theme.set_color(StringName("icon_%s_color" % state), LINK_BUTTON, GREY)
	theme.set_color(&"icon_disabled_color", LINK_BUTTON, Color(GREY, 0.6))
	# The key under the focus is golden; its brackets reach beyond the key.
	theme.set_font(&"font", KEY, fonts[&"menu_heading"])
	var golden: FrameStyleBox = _frame(&"window_key_focus", ["key_focus", 47, 47, 17], SCALE)
	theme.set_stylebox(&"focus", KEY, golden)
	theme.set_color(&"font_focus_color", KEY, Color(1.0, 0.93, 0.78, 1.0))


static func _cards(theme: Theme) -> void:
	for variation: StringName in [CARD, CARD_EMPTY]:
		var golden: bool = variation == CARD
		theme.set_type_variation(variation, &"Button")
		var spec: Array = ["card_gold", 182, 120, 22] if golden else ["card_steel", 120, 110, 10]
		for state: StringName in UiScreenTheme.BUTTON_TINTS:
			var box: FrameStyleBox = _frame("%s_%s" % [variation, state], spec, CARD_SCALE)
			if golden:
				box.border_right = 172.0
			box.tint = UiScreenTheme.BUTTON_TINTS[state]
			theme.set_stylebox(state, variation, box)
		theme.set_stylebox(&"focus", variation, UiScreenTheme.focus_ring(variation))
	theme.set_type_variation(CARD_BAR, &"ProgressBar")
	var groove: StyleBoxFlat = StyleBoxFlat.new()
	groove.bg_color = Color(0.1, 0.08, 0.04, 0.6)
	groove.border_color = Color(0.75, 0.57, 0.25, 1.0)
	groove.set_border_width_all(1)
	groove.resource_scene_unique_id = "card_bar_groove"
	theme.set_stylebox(&"background", CARD_BAR, groove)
	var fill: StyleBoxFlat = StyleBoxFlat.new()
	fill.bg_color = Color(0.98, 0.76, 0.38, 1.0)
	fill.border_color = Color(0, 0, 0, 0)
	fill.set_border_width_all(2)
	fill.resource_scene_unique_id = "card_bar_fill"
	theme.set_stylebox(&"fill", CARD_BAR, fill)


static func _containers(theme: Theme) -> void:
	theme.set_type_variation(CODE_BRACKETS, &"PanelContainer")
	var brackets: BracketStyleBox = BracketStyleBox.new()
	brackets.color = CYAN
	brackets.arm = 21.0
	brackets.thickness = 3.0
	brackets.resource_scene_unique_id = "window_code_brackets"
	UiScreenTheme.set_margins(brackets, 38.0, 0.0)
	theme.set_stylebox(&"panel", CODE_BRACKETS, brackets)
	for spec: Array in [[PAGE, 24], [OVERLAP, -28], [CARDS, 21]]:
		var type: StringName = spec[0]
		var separation: int = spec[1]
		theme.set_type_variation(type, &"VBoxContainer")
		theme.set_constant(&"separation", type, separation)
		var small: StringName = UiScreenTheme.small(type, true)
		theme.set_type_variation(small, &"VBoxContainer")
		theme.set_constant(&"separation", small, separation if separation < 0 else 8)
	theme.set_type_variation(CARD_ROW, &"HFlowContainer")
	theme.set_constant(&"h_separation", CARD_ROW, 6)
	theme.set_constant(&"v_separation", CARD_ROW, 0)
	theme.set_type_variation(LINK_FLOW, &"HFlowContainer")
	theme.set_constant(&"h_separation", LINK_FLOW, 24)
	theme.set_constant(&"v_separation", LINK_FLOW, 8)
	theme.set_type_variation(PICTURE_MARGIN, &"MarginContainer")
	for side: String in ["left", "top", "right", "bottom"]:
		theme.set_constant(StringName("margin_" + side), PICTURE_MARGIN, 6 if side == "bottom" else 12)
	theme.set_type_variation(CARD_ITEM, &"HBoxContainer")
	theme.set_constant(&"separation", CARD_ITEM, 5)
	theme.set_type_variation(KEYS, &"GridContainer")
	theme.set_constant(&"h_separation", KEYS, 10)
	theme.set_constant(&"v_separation", KEYS, 5)
	theme.set_type_variation(ACTIONS, &"HBoxContainer")
	theme.set_constant(&"separation", ACTIONS, 23)
