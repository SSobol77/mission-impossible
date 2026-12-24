# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Builder of the main UI theme (M3-12, docs/assets/14-ui.md §1-2). `tools/gen_theme.gd` saves
## `build()` to `assets/ui/ui_neu_theme_main.tres`, which `project.godot` sets as the project theme
## (`gui/theme/custom`), so every Control uses it without per-control overrides.
##
## Controls pick a look with `theme_type_variation` (constants below); sizes are viewport units at
## the 1920×1080 base resolution (scaled with the window by `canvas_items` stretch).
## Fonts: Inter (body, buttons; variable `wght` 400/600), Rajdhani SemiBold (headings, HUD numbers),
## JetBrains Mono (debug). Every font falls back to Inter and then JetBrains Mono for symbols
## (▸ ⚠ ✓ ✗ ★ ☆) and diacritics; Polish coverage is tested (tests/unit/ui/test_ui_theme.gd).
class_name UiTheme
extends RefCounted

const PATH: String = "res://assets/ui/ui_neu_theme_main.tres"
const FONT_INTER: String = "res://assets/ui/fonts/ui_neu_font_inter_var.ttf"
const FONT_RAJDHANI: String = "res://assets/ui/fonts/ui_neu_font_rajdhani_semibold.ttf"
const FONT_MONO: String = "res://assets/ui/fonts/ui_neu_font_jetbrainsmono_regular.ttf"
## Main menu of the owner's design (M8-13): Rajdhani Bold heading, Roboto Medium buttons (Latin, Cyrillic).
const FONT_STENCIL: String = "res://assets/ui/fonts/ui_neu_font_sairastencil_regular.ttf"
const FONT_MENU_HEADING: String = "res://assets/ui/fonts/ui_neu_font_rajdhani_bold.ttf"
const FONT_MENU: String = "res://assets/ui/fonts/ui_neu_font_roboto_medium.ttf"
## Running text of the campaign map, briefing and hangar (M8-14, UiScreenTheme).
const FONT_SCREEN_BODY: String = "res://assets/ui/fonts/ui_neu_font_roboto_regular.ttf"
## Simplified Chinese fallback (M7-08): static Regular subset of Noto Sans SC, tools/gen_cjk_font.py.
const FONT_CJK: String = "res://assets/ui/fonts/ui_neu_font_notosanssc_subset.ttf"

# Palette (docs/assets/11-art-bible.md, docs/assets/14-ui.md §1).
const INK: Color = Color(0.0549, 0.0902, 0.149, 1.0)
const PANEL: Color = Color(0.0549, 0.0902, 0.149, 0.8)
const BACKDROP: Color = Color(0.0549, 0.0902, 0.149, 0.82)
## Behind the pause and results windows: the stopped battle stays visible (M8-17).
const BATTLE_BACKDROP: Color = Color(0.015, 0.03, 0.05, 0.5)
const BORDER: Color = Color(0.373, 0.827, 0.953, 0.4)
const ACCENT: Color = Color(0.373, 0.827, 0.953, 1.0)
const TEXT: Color = Color(0.91, 0.933, 0.961, 1.0)
const TEXT_DIM: Color = Color(0.624, 0.69, 0.765, 1.0)
const OBJECTIVE: Color = Color(0.949, 0.761, 0.188, 1.0)
const ALLY: Color = Color(0.176, 0.424, 0.875, 1.0)
const ENEMY: Color = Color(0.784, 0.192, 0.169, 1.0)
const DANGER: Color = Color(1.0, 0.353, 0.278, 1.0)
const BUTTON_FILL: Color = Color(0.086, 0.137, 0.227, 0.92)
const CORNER: int = 6

# Type variations.
const TITLE: StringName = &"TitleLabel"
const HEADING: StringName = &"HeadingLabel"
const DIM: StringName = &"DimLabel"
const REWARD: StringName = &"RewardLabel"
const HUD: StringName = &"HudLabel"
const HUD_SMALL: StringName = &"HudSmallLabel"
const HUD_BANNER: StringName = &"HudBannerLabel"
const HUD_PROMPT: StringName = &"HudPromptLabel"
const MONO: StringName = &"MonoLabel"
const STEPPER: StringName = &"StepperButton"
## Campaign map node (M6-08), styled in UiScreenTheme.
const MAP_NODE: StringName = &"MapNodeButton"
const HUD_PANEL: StringName = &"HudPanel"
const MENU_BOX: StringName = &"MenuBox"
const WIDE_ROW: StringName = &"WideRow"
const SCREEN_MARGIN: StringName = &"ScreenMargin"
## Margin of full-screen menus (ScreenMargin), before the safe-area insets (SafeAreaMargin).
const SCREEN_MARGIN_PX: int = 48
const MENU_HEADING: StringName = &"MenuHeadingLabel"
const MENU_VERSION: StringName = &"MenuVersionLabel"
## Column and rows of the main menu; the tight and small columns are for phones, where
## buttons keep 48 dp.
const MENU_COLUMN: StringName = &"MenuColumn"
const MENU_COLUMN_TIGHT: StringName = &"MenuColumnTight"
const MENU_COLUMN_SMALL: StringName = &"MenuColumnSmall"
const MENU_ROW: StringName = &"MenuRow"
const MENU_GLOBE: StringName = &"MenuGlobeButton"
## Language choice: a small steel button, golden while it is the language in use.
const MENU_CHOICE: StringName = &"MenuChoiceButton"
## Main menu button variation -> [picture, left border, right border] in pixels of the design picture
## (tools/gen_menu_art.py), rim included.
const MENU_FRAMES: Dictionary[StringName, Array] = {
	&"MenuGoldButton": ["gold", 152, 152],
	&"MenuWideButton": ["wide", 126, 126],
	&"MenuLeftButton": ["left", 112, 72],
	&"MenuRightButton": ["right", 72, 112],
	&"MenuSmallButton": ["small", 68, 68],
	&"MenuFootButton": ["foot", 36, 36],
	MENU_GLOBE: ["globe", 142, 60],
	MENU_CHOICE: ["small", 68, 68],
}
const MENU_FRAME_PATH: String = "res://assets/ui/screens/ui_neu_menu_button_%s.png"
## The design picture is 1408 pixels tall and stands for the 1080-unit viewport.
const MENU_DESIGN_SCALE: float = 1080.0 / 1408.0
const MENU_TEXT: Color = Color(0.95, 0.965, 0.975, 1.0)
const MENU_CHOSEN_TINT: Color = Color(2.4, 1.6, 0.6, 1.0)
const MENU_HEADING_COLOR: Color = Color(0.89, 0.9, 0.91, 1.0)
## Button text of the design: 26 px capitals on its 1408-pixel height.
const MENU_BUTTON_SIZE: int = 27
const MENU_TEXT_DIM: Color = Color(0.66, 0.69, 0.71, 1.0)
const MENU_GLOBE_COLOR: Color = Color(0.44, 0.76, 0.89, 1.0)

## Label variation -> [font key, size, colour, outline size]. Font keys: body, semibold, heading, mono.
const LABELS: Dictionary[StringName, Array] = {
	TITLE: [&"heading", 64, TEXT, 0],
	HEADING: [&"heading", 40, TEXT, 0],
	DIM: [&"body", 20, TEXT_DIM, 0],
	REWARD: [&"heading", 36, OBJECTIVE, 0],
	HUD: [&"heading", 28, TEXT, 6],
	HUD_SMALL: [&"body", 21, TEXT, 6],
	HUD_BANNER: [&"heading", 52, TEXT, 8],
	HUD_PROMPT: [&"semibold", 30, OBJECTIVE, 6],
	MONO: [&"mono", 18, TEXT, 5],
	MENU_HEADING: [&"menu_heading", 38, MENU_HEADING_COLOR, 0],
	MENU_VERSION: [&"menu", 18, MENU_TEXT_DIM, 0],
}

const BODY_SIZE: int = 22
const BUTTON_SIZE: int = 28


## Builds the theme. Sub-resources get stable ids so the saved file is reproducible.
static func build() -> Theme:
	var theme: Theme = Theme.new()
	var fonts: Dictionary[StringName, Font] = _fonts()
	theme.default_font = fonts[&"body"]
	theme.default_font_size = BODY_SIZE
	_labels(theme, fonts)
	_buttons(theme, fonts)
	_menu(theme, fonts)
	_containers(theme)
	_bars(theme)
	_tabs(theme, fonts)
	_sliders(theme)
	UiScreenTheme.build(theme, fonts)
	UiWindowTheme.build(theme, fonts)
	UiDialogTheme.build(theme, fonts)
	UiFlightTheme.build(theme, fonts)
	UiReportTheme.build(theme, fonts)
	return theme


static func _fonts() -> Dictionary[StringName, Font]:
	var inter: FontFile = load(FONT_INTER)
	var rajdhani: FontFile = load(FONT_RAJDHANI)
	var mono: FontFile = load(FONT_MONO)
	var wght: int = TextServerManager.get_primary_interface().name_to_tag("wght")
	var body: FontVariation = _variation(&"font_body", inter, {wght: 400})
	var semibold: FontVariation = _variation(&"font_semibold", inter, {wght: 600})
	var heading: FontVariation = _variation(&"font_heading", rajdhani, {})
	var code: FontVariation = _variation(&"font_mono", mono, {})
	var symbols: FontVariation = _variation(&"font_symbols", mono, {})
	var cjk: FontFile = load(FONT_CJK)
	# Inter covers Latin, Polish and Cyrillic; Rajdhani headings fall back to body for Cyrillic and CJK.
	body.fallbacks = [symbols, cjk]
	semibold.fallbacks = [symbols, cjk]
	heading.fallbacks = [body, symbols]
	code.fallbacks = [body]
	var menu: FontVariation = _variation(&"font_menu", load(FONT_MENU) as FontFile, {})
	var menu_heading: FontVariation = _variation(&"font_menu_heading", load(FONT_MENU_HEADING) as FontFile, {})
	var screen_body: FontVariation = _variation(&"font_screen_body", load(FONT_SCREEN_BODY) as FontFile, {})
	var stencil: FontVariation = _variation(&"font_stencil", load(FONT_STENCIL) as FontFile, {})
	menu.fallbacks = [semibold]
	screen_body.fallbacks = [body]
	menu_heading.fallbacks = [menu]
	# The font leaves much air above and below its capitals.
	stencil.spacing_top = -14
	stencil.spacing_bottom = -14
	stencil.fallbacks = [menu_heading]
	return {
		&"body": body,
		&"semibold": semibold,
		&"heading": heading,
		&"mono": code,
		&"menu": menu,
		&"menu_heading": menu_heading,
		&"screen_body": screen_body,
		&"stencil": stencil,
	}


static func _variation(id: StringName, base: Font, opentype: Dictionary) -> FontVariation:
	var font: FontVariation = FontVariation.new()
	font.base_font = base
	font.variation_opentype = opentype
	font.resource_scene_unique_id = String(id)
	return font


static func _labels(theme: Theme, fonts: Dictionary[StringName, Font]) -> void:
	theme.set_color(&"font_color", &"Label", TEXT)
	theme.set_color(&"font_outline_color", &"Label", INK)
	theme.set_constant(&"outline_size", &"Label", 0)
	theme.set_constant(&"line_spacing", &"Label", 2)
	for variation: StringName in LABELS:
		var spec: Array = LABELS[variation]
		var font_key: StringName = spec[0]
		var size: int = spec[1]
		var color: Color = spec[2]
		var outline: int = spec[3]
		theme.set_type_variation(variation, &"Label")
		theme.set_font(&"font", variation, fonts[font_key])
		theme.set_font_size(&"font_size", variation, size)
		theme.set_color(&"font_color", variation, color)
		theme.set_constant(&"outline_size", variation, outline)


static func _buttons(theme: Theme, fonts: Dictionary[StringName, Font]) -> void:
	for type: StringName in [&"Button", &"CheckButton", &"OptionButton"]:
		theme.set_font(&"font", type, fonts[&"semibold"])
		theme.set_font_size(&"font_size", type, BUTTON_SIZE)
		theme.set_color(&"font_color", type, TEXT)
		theme.set_color(&"font_hover_color", type, TEXT)
		theme.set_color(&"font_pressed_color", type, INK)
		theme.set_color(&"font_focus_color", type, TEXT)
		theme.set_color(&"font_hover_pressed_color", type, INK)
		theme.set_color(&"font_disabled_color", type, Color(TEXT_DIM, 0.5))
		theme.set_constant(&"h_separation", type, 12)
		var key: String = String(type).to_snake_case()
		theme.set_stylebox(&"normal", type, _box("%s_normal" % key, BUTTON_FILL, BORDER, 1, 24, 14))
		theme.set_stylebox(&"hover", type, _box("%s_hover" % key, BUTTON_FILL.lightened(0.08), ACCENT, 1, 24, 14))
		theme.set_stylebox(&"pressed", type, _box("%s_pressed" % key, ACCENT, ACCENT, 1, 24, 14))
		theme.set_stylebox(&"hover_pressed", type, _box("%s_hover_pressed" % key, ACCENT, ACCENT, 1, 24, 14))
		theme.set_stylebox(
			&"disabled", type, _box("%s_disabled" % key, Color(BUTTON_FILL, 0.5), Color(BORDER, 0.2), 1, 24, 14)
		)
		var focus: StyleBoxFlat = _box("%s_focus" % key, Color(0, 0, 0, 0), OBJECTIVE, 3, 24, 14)
		focus.draw_center = false
		focus.expand_margin_left = 3
		focus.expand_margin_right = 3
		focus.expand_margin_top = 3
		focus.expand_margin_bottom = 3
		theme.set_stylebox(&"focus", type, focus)
	# A switch shows its own state: an "on" CheckButton keeps the normal look (no accent fill).
	for state: StringName in [&"pressed", &"hover_pressed"]:
		var source: StringName = &"normal" if state == &"pressed" else &"hover"
		theme.set_stylebox(state, &"CheckButton", theme.get_stylebox(source, &"CheckButton"))
	theme.set_color(&"font_pressed_color", &"CheckButton", TEXT)
	theme.set_color(&"font_hover_pressed_color", &"CheckButton", TEXT)
	theme.set_type_variation(STEPPER, &"Button")
	theme.set_font(&"font", STEPPER, fonts[&"heading"])
	theme.set_font_size(&"font_size", STEPPER, 34)


## Main menu buttons (M8-13): frames cut from the owner's design; every state is a tint of the same
## frame, and keyboard or gamepad focus adds the yellow ring of the other buttons.
static func _menu(theme: Theme, fonts: Dictionary[StringName, Font]) -> void:
	var tints: Dictionary[StringName, Color] = {
		&"normal": Color.WHITE,
		&"hover": Color(1.25, 1.25, 1.25, 1.0),
		&"pressed": Color(0.7, 0.7, 0.7, 1.0),
		&"hover_pressed": Color(0.7, 0.7, 0.7, 1.0),
		&"disabled": Color(0.6, 0.6, 0.6, 0.6),
	}
	for variation: StringName in MENU_FRAMES:
		var spec: Array = MENU_FRAMES[variation]
		var picture: String = spec[0]
		var globe: bool = variation == MENU_GLOBE
		theme.set_type_variation(variation, &"Button")
		theme.set_font(&"font", variation, fonts[&"menu"])
		theme.set_font_size(&"font_size", variation, MENU_BUTTON_SIZE)
		for color: StringName in [&"font_color", &"font_hover_color", &"font_focus_color"]:
			theme.set_color(color, variation, MENU_TEXT)
		for color: StringName in [&"font_pressed_color", &"font_hover_pressed_color"]:
			theme.set_color(color, variation, MENU_TEXT)
		for state: StringName in tints:
			var box: FrameStyleBox = FrameStyleBox.new()
			box.texture = load(MENU_FRAME_PATH % picture)
			box.units_per_pixel = MENU_DESIGN_SCALE
			box.border_left = spec[1]
			box.border_right = spec[2]
			box.border_top = 40.0
			box.border_bottom = 40.0
			box.rim = 10.0
			box.tint = tints[state]
			if variation == MENU_CHOICE and state in [&"pressed", &"hover_pressed"]:
				box.tint = MENU_CHOSEN_TINT
			# The globe stands left of the dark field that holds the language code.
			box.content_margin_left = 25.0 if globe else 14.0
			box.content_margin_right = 28.0 if globe else 14.0
			box.content_margin_top = 8.0
			box.content_margin_bottom = 8.0
			box.resource_scene_unique_id = "%s_%s" % [String(variation).to_snake_case(), state]
			theme.set_stylebox(state, variation, box)
		var focus: StyleBoxFlat = _box(
			"%s_focus" % String(variation).to_snake_case(), Color(0, 0, 0, 0), OBJECTIVE, 3, 14, 8
		)
		focus.draw_center = false
		focus.set_corner_radius_all(18)
		focus.corner_detail = 1
		focus.set_expand_margin_all(4)
		theme.set_stylebox(&"focus", variation, focus)
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus"]:
		theme.set_color(StringName("icon_%s_color" % state), MENU_GLOBE, MENU_GLOBE_COLOR)
	theme.set_constant(&"icon_max_width", MENU_GLOBE, 52)
	theme.set_constant(&"h_separation", MENU_GLOBE, 16)


static func _containers(theme: Theme) -> void:
	theme.set_stylebox(&"panel", &"PanelContainer", _box("panel", PANEL, BORDER, 1, 32, 28))
	theme.set_stylebox(&"panel", &"Panel", _box("panel_plain", PANEL, BORDER, 1, 0, 0))
	theme.set_type_variation(HUD_PANEL, &"PanelContainer")
	theme.set_stylebox(&"panel", HUD_PANEL, _box("hud_panel", Color(INK, 0.7), Color(0, 0, 0, 0), 0, 14, 10))
	theme.set_constant(&"separation", &"VBoxContainer", 10)
	theme.set_constant(&"separation", &"HBoxContainer", 12)
	theme.set_type_variation(MENU_BOX, &"VBoxContainer")
	theme.set_constant(&"separation", MENU_BOX, 16)
	theme.set_type_variation(MENU_COLUMN, &"VBoxContainer")
	theme.set_constant(&"separation", MENU_COLUMN, 16)
	theme.set_type_variation(MENU_COLUMN_TIGHT, &"VBoxContainer")
	theme.set_constant(&"separation", MENU_COLUMN_TIGHT, 8)
	theme.set_type_variation(MENU_COLUMN_SMALL, &"VBoxContainer")
	theme.set_constant(&"separation", MENU_COLUMN_SMALL, 5)
	theme.set_type_variation(MENU_ROW, &"HBoxContainer")
	theme.set_constant(&"separation", MENU_ROW, 20)
	theme.set_type_variation(WIDE_ROW, &"HBoxContainer")
	theme.set_constant(&"separation", WIDE_ROW, 24)
	theme.set_type_variation(SCREEN_MARGIN, &"MarginContainer")
	for side: StringName in [&"margin_left", &"margin_right", &"margin_top", &"margin_bottom"]:
		theme.set_constant(side, SCREEN_MARGIN, SCREEN_MARGIN_PX)


static func _bars(theme: Theme) -> void:
	theme.set_stylebox(&"background", &"ProgressBar", _box("bar_bg", Color(INK, 0.7), BORDER, 1, 0, 0))
	theme.set_stylebox(&"fill", &"ProgressBar", _box("bar_fill", ACCENT, Color(0, 0, 0, 0), 0, 0, 0))
	theme.set_color(&"font_color", &"ProgressBar", TEXT)


## Settings tabs (M5-09): touch-sized tabs (at least 64 px tall) in the button font.
static func _tabs(theme: Theme, fonts: Dictionary[StringName, Font]) -> void:
	var selected: StyleBoxFlat = _box("tab_selected", ACCENT, ACCENT, 1, 22, 18)
	var unselected: StyleBoxFlat = _box("tab_unselected", BUTTON_FILL, BORDER, 1, 22, 18)
	var hovered: StyleBoxFlat = _box("tab_hovered", BUTTON_FILL.lightened(0.08), ACCENT, 1, 22, 18)
	var focus: StyleBoxFlat = _box("tab_focus", Color(0, 0, 0, 0), OBJECTIVE, 3, 22, 18)
	focus.draw_center = false
	for type: StringName in [&"TabContainer", &"TabBar"]:
		theme.set_font(&"font", type, fonts[&"semibold"])
		theme.set_font_size(&"font_size", type, 24)
		theme.set_color(&"font_selected_color", type, INK)
		theme.set_color(&"font_unselected_color", type, TEXT_DIM)
		theme.set_color(&"font_hovered_color", type, TEXT)
		theme.set_stylebox(&"tab_selected", type, selected)
		theme.set_stylebox(&"tab_unselected", type, unselected)
		theme.set_stylebox(&"tab_hovered", type, hovered)
		theme.set_stylebox(&"tab_focus", type, focus)
	theme.set_stylebox(&"panel", &"TabContainer", _box("tab_panel", Color(0, 0, 0, 0), BORDER, 1, 20, 20))


## Settings sliders (M5-09): a thick track and accent fill, readable at arm's length.
static func _sliders(theme: Theme) -> void:
	theme.set_stylebox(&"slider", &"HSlider", _box("slider_track", Color(INK, 0.9), BORDER, 1, 0, 5))
	theme.set_stylebox(&"grabber_area", &"HSlider", _box("slider_fill", ACCENT, ACCENT, 0, 0, 5))
	theme.set_stylebox(
		&"grabber_area_highlight", &"HSlider", _box("slider_fill_hl", ACCENT.lightened(0.15), ACCENT, 0, 0, 5)
	)
	var focus: StyleBoxFlat = _box("slider_focus", Color(0, 0, 0, 0), OBJECTIVE, 3, 0, 0)
	focus.draw_center = false
	theme.set_stylebox(&"focus", &"HSlider", focus)


static func _box(
	id: String, fill: Color, border: Color, border_px: int, margin_h: float, margin_v: float
) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(border_px)
	box.set_corner_radius_all(CORNER)
	box.content_margin_left = margin_h
	box.content_margin_right = margin_h
	box.content_margin_top = margin_v
	box.content_margin_bottom = margin_v
	box.anti_aliasing = true
	box.resource_scene_unique_id = id
	return box
