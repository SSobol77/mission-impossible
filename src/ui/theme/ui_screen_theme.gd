# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Theme part of the campaign map, the briefing and the hangar (M8-14, docs/assets/14-ui.md §2), rebuilt
## from the owner's pictures: frames cut out by `tools/gen_screen_art.py`, Rajdhani Bold titles and Roboto
## text. `UiTheme.build()` calls `build()`; screens pick the looks with `theme_type_variation`.
## The pictures stand for a 1080-unit viewport. Phones have 590-680 units, so labels have a small variation
## (`small()`), which screens use below COMPACT_HEIGHT.
class_name UiScreenTheme
extends RefCounted

const ART: String = "res://assets/ui/screens/ui_neu_%s.png"
const COMPACT_HEIGHT: float = 800.0

const GOLD: Color = Color(0.937, 0.784, 0.51, 1.0)
const GOLD_BRIGHT: Color = Color(1.0, 0.79, 0.35, 1.0)
const LIGHT: Color = Color(0.93, 0.945, 0.95, 1.0)
const BODY: Color = Color(0.86, 0.885, 0.895, 1.0)
const DIM: Color = Color(0.63, 0.68, 0.7, 1.0)
const CYAN: Color = Color(0.4, 0.72, 0.84, 1.0)
const LINE: Color = Color(0.42, 0.52, 0.57, 0.5)

# Labels.
const TITLE: StringName = &"ScreenTitleLabel"
const GOLD_TITLE: StringName = &"ScreenGoldTitleLabel"
const HEADING: StringName = &"ScreenHeadingLabel"
const GOLD_HEADING: StringName = &"ScreenGoldHeadingLabel"
const TEXT: StringName = &"ScreenTextLabel"
const NOTE: StringName = &"ScreenNoteLabel"
const DIM_NOTE: StringName = &"ScreenDimLabel"
const CYAN_NOTE: StringName = &"ScreenCyanLabel"
## Dim caption and light value of one line of data.
const CAPTION: StringName = &"ScreenCaptionLabel"
const VALUE: StringName = &"ScreenValueLabel"
## Aircraft name, stat caption and the caption of the active aircraft (hangar).
const NAME: StringName = &"ScreenNameLabel"
const STAT: StringName = &"ScreenStatLabel"
const BADGE: StringName = &"ScreenBadgeLabel"
const REWARD: StringName = &"ScreenRewardLabel"
const PLATE: StringName = &"ScreenPlateLabel"

# Buttons.
const GOLD_BUTTON: StringName = &"ScreenGoldButton"
const STEEL_BUTTON: StringName = &"ScreenSteelButton"
## The same frames with larger text for the tall buttons of the briefing.
const GOLD_BUTTON_LARGE: StringName = &"ScreenGoldLargeButton"
const STEEL_BUTTON_LARGE: StringName = &"ScreenSteelLargeButton"
## Steel button that turns into the glowing cyan frame while it is chosen (aircraft, loadout).
const CHOICE_BUTTON: StringName = &"ScreenChoiceButton"
## Narrow twins for the columns of a phone (M8-25).
const GOLD_BUTTON_SMALL: StringName = &"ScreenGoldButtonSmall"
const CHOICE_BUTTON_SMALL: StringName = &"ScreenChoiceButtonSmall"
const UPGRADE_BUTTON_SMALL: StringName = &"ScreenUpgradeButtonSmall"
## Aircraft of the hangar list: a choice button with room for its badge on the left.
const AIRCRAFT_BUTTON: StringName = &"ScreenAircraftButton"
const AIRCRAFT_BUTTON_SMALL: StringName = &"ScreenAircraftSmallButton"
## Campaign upgrade: a steel button with room for the level lamps on the right.
const UPGRADE_BUTTON: StringName = &"ScreenUpgradeButton"
const ICON_BUTTON: StringName = &"ScreenIconButton"

# Containers.
const MAP_PANEL: StringName = &"ScreenMapPanel"
const TEXT_PANEL: StringName = &"ScreenTextPanel"
const DETAILS_PANEL: StringName = &"ScreenDetailsPanel"
const STATS_PANEL: StringName = &"ScreenStatsPanel"
const TITLE_PLATE: StringName = &"ScreenTitlePlate"
const BRACKETS: StringName = &"ScreenBracketPanel"
## Dark panel of the aircraft list under the title plate, and the margin that moves both to the left.
const LIST_PANEL: StringName = &"ScreenListPanel"
## Keeps the glow of the list's buttons inside its scroll area.
const LIST_MARGIN: StringName = &"ScreenListMargin"
const BLEED_MARGIN: StringName = &"ScreenBleedMargin"
## Level lamp of an upgrade, off and on.
const LAMP: StringName = &"ScreenLamp"
const LAMP_ON: StringName = &"ScreenLampOn"
const COLUMN: StringName = &"ScreenColumn"
## Column of the briefing on large screens.
const LOOSE_COLUMN: StringName = &"ScreenLooseColumn"
## Rows of the stat bars.
const TIGHT_COLUMN: StringName = &"ScreenTightColumn"
const STATS_GRID: StringName = &"ScreenStatsGrid"
const ROW: StringName = &"ScreenRow"
## Columns of the briefing.
const WIDE_COLUMNS: StringName = &"ScreenWideColumns"
## Open bracket at the right end of the briefing title.
const TITLE_BRACKET: StringName = &"ScreenTitleBracket"
## Small round lamp; its colour is the control's `self_modulate`.
const DOT: StringName = &"ScreenDot"
const STAT_BAR: StringName = &"ScreenStatBar"

## Label variation -> [font key, size, colour, size on small screens]; the small variation has the suffix
## "Small".
const LABELS: Dictionary[StringName, Array] = {
	TITLE: [&"menu_heading", 58, LIGHT, 38],
	GOLD_TITLE: [&"menu_heading", 66, GOLD, 42],
	HEADING: [&"menu_heading", 37, LIGHT, 30],
	GOLD_HEADING: [&"menu_heading", 50, GOLD, 34],
	TEXT: [&"screen_body", 29, BODY, 22],
	NOTE: [&"screen_body", 21, BODY, 20],
	DIM_NOTE: [&"screen_body", 21, DIM, 19],
	CYAN_NOTE: [&"screen_body", 21, CYAN, 19],
	NAME: [&"heading", 38, LIGHT, 28],
	STAT: [&"screen_body", 23, BODY, 19],
	BADGE: [&"screen_body", 16, Color(0.62, 0.86, 0.95, 1.0), 15],
	CAPTION: [&"screen_body", 28, DIM, 21],
	VALUE: [&"screen_body", 28, BODY, 21],
	REWARD: [&"heading", 34, GOLD_BRIGHT, 28],
	PLATE: [&"menu_heading", 52, Color(0.78, 0.8, 0.81, 1.0), 38],
}

## Container variation -> [picture, left, top, right, bottom border in picture pixels (rim included),
## horizontal and vertical content margin in units].
const PANELS: Dictionary[StringName, Array] = {
	MAP_PANEL: ["map_panel", 60, 60, 60, 60, 36, 26],
	TEXT_PANEL: ["briefing_text", 60, 60, 60, 60, 36, 24],
	DETAILS_PANEL: ["hangar_details", 60, 60, 60, 60, 22, 18],
	STATS_PANEL: ["hangar_stats", 110, 60, 110, 60, 26, 16],
	TITLE_PLATE: ["hangar_title", 66, 50, 140, 50, 50, 8],
}
## Left part of an aircraft button (wide, compact screens) and right part of an upgrade button that hold no text.
const BADGE_WIDTH: float = 112.0
## The frame of an aircraft icon on phones is smaller than its touch area (in picture pixels).
const AIRCRAFT_ICON_INSET: float = 9.0
const LAMP_WIDTH: float = 50.0
## The hangar's left column starts this far before the screen margin, and its plates at the screen edge.
const BLEED: float = 24.0
const RIM: float = 10.0
## Button frame -> [picture, horizontal border, vertical border, rim] in picture pixels.
const BUTTON_FRAMES: Dictionary[StringName, Array] = {
	GOLD_BUTTON: ["button_gold", 120, 44, 10],
	STEEL_BUTTON: ["button_steel", 90, 44, 10],
	GOLD_BUTTON_LARGE: ["button_gold", 120, 44, 10],
	STEEL_BUTTON_LARGE: ["button_steel", 90, 44, 10],
	CHOICE_BUTTON: ["button_steel", 90, 44, 10],
	AIRCRAFT_BUTTON: ["button_steel", 90, 44, 10],
	AIRCRAFT_BUTTON_SMALL: ["button_steel", 90, 44, 10],
	UPGRADE_BUTTON: ["button_steel", 90, 44, 10],
	GOLD_BUTTON_SMALL: ["button_gold", 120, 44, 10],
	CHOICE_BUTTON_SMALL: ["button_steel", 90, 44, 10],
	UPGRADE_BUTTON_SMALL: ["button_steel", 90, 44, 10],
	UiTheme.MAP_NODE: ["map_node", 48, 44, 10],
}
const BUTTON_TINTS: Dictionary[StringName, Color] = {
	&"normal": Color.WHITE,
	&"hover": Color(1.25, 1.25, 1.25, 1.0),
	&"pressed": Color(0.7, 0.7, 0.7, 1.0),
	&"hover_pressed": Color(0.7, 0.7, 0.7, 1.0),
	&"disabled": Color(0.62, 0.62, 0.62, 0.85),
}


static func build(theme: Theme, fonts: Dictionary[StringName, Font]) -> void:
	for variation: StringName in LABELS:
		var spec: Array = LABELS[variation]
		for compact: bool in [false, true]:
			var type: StringName = small(variation, compact)
			theme.set_type_variation(type, &"Label")
			var font: StringName = spec[0]
			var size: int = spec[3] if compact else spec[1]
			var color: Color = spec[2]
			theme.set_font(&"font", type, fonts[font])
			theme.set_font_size(&"font_size", type, size)
			theme.set_color(&"font_color", type, color)
			theme.set_color(&"font_shadow_color", type, Color(0, 0, 0, 0.55))
			theme.set_constant(&"shadow_offset_x", type, 0)
			theme.set_constant(&"shadow_offset_y", type, 2)
			if variation == TEXT:
				theme.set_constant(&"line_spacing", type, 0 if compact else -1)
	for variation: StringName in PANELS:
		var spec: Array = PANELS[variation]
		var box: FrameStyleBox = _frame(variation, [spec[0], spec[1], spec[2], RIM])
		box.border_right = spec[3]
		box.border_bottom = spec[4]
		var horizontal: float = spec[5]
		var vertical: float = spec[6]
		set_margins(box, horizontal, vertical)
		if variation == TITLE_PLATE:
			box.bleed_left = UiTheme.SCREEN_MARGIN_PX - BLEED
			box.content_margin_left = BLEED
		theme.set_type_variation(variation, &"PanelContainer")
		theme.set_stylebox(&"panel", variation, box)
	_buttons(theme, fonts)
	_map_nodes(theme)
	_small_parts(theme)


## Variation of a label for this screen: the small one on phones.
static func small(variation: StringName, compact: bool) -> StringName:
	return StringName("%sSmall" % variation) if compact else variation


static func is_compact(view: Vector2) -> bool:
	return view.y < COMPACT_HEIGHT


static func picture(art: String) -> Texture2D:
	return load(ART % art) as Texture2D


## Full-screen picture behind a screen: keeps its aspect and covers the viewport.
static func backdrop(art: String) -> TextureRect:
	var out: TextureRect = image(picture(art), Vector2.ZERO)
	out.name = "Backdrop"
	out.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	out.set_anchors_preset(Control.PRESET_FULL_RECT)
	return out


## Picture of `units` size that never takes input.
static func image(texture: Texture2D, units: Vector2) -> TextureRect:
	var out: TextureRect = TextureRect.new()
	out.texture = texture
	out.custom_minimum_size = units
	out.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	out.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	out.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	out.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return out


## Label that wraps inside its column.
static func label(text: String, variation: StringName) -> Label:
	var out: Label = UiKit.label(text, variation)
	out.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return out


## Menu button in one of the frames of this theme, with an optional icon at its left edge.
static func button(
	text: String, on_pressed: Callable, sound: StringName, variation: StringName, icon: String = ""
) -> Button:
	var out: Button = UiKit.button(text, on_pressed, sound)
	out.theme_type_variation = variation
	if icon != "":
		out.icon = picture("icon_" + icon)
	return out


static func _buttons(theme: Theme, fonts: Dictionary[StringName, Font]) -> void:
	for variation: StringName in BUTTON_FRAMES:
		var spec: Array = BUTTON_FRAMES[variation]
		theme.set_type_variation(variation, &"Button")
		theme.set_font(&"font", variation, fonts[&"menu"])
		theme.set_font_size(&"font_size", variation, 38 if variation in [GOLD_BUTTON_LARGE, STEEL_BUTTON_LARGE] else 28)
		theme.set_constant(&"icon_max_width", variation, 44)
		theme.set_constant(&"h_separation", variation, 10)
		for color: StringName in [
			&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color", &"font_hover_pressed_color"
		]:
			theme.set_color(color, variation, UiTheme.MENU_TEXT)
		theme.set_color(&"font_disabled_color", variation, DIM)
		theme.set_color(&"icon_disabled_color", variation, Color(1, 1, 1, 0.55))
		for state: StringName in BUTTON_TINTS:
			var box: FrameStyleBox = _frame("%s_%s" % [variation, state], spec)
			box.tint = BUTTON_TINTS[state]
			# The chevrons of the golden frame stay free of text.
			set_margins(
				box,
				(
					72.0
					if variation == GOLD_BUTTON_SMALL
					else 76.0 if variation in [GOLD_BUTTON, GOLD_BUTTON_LARGE] else 24.0
				),
				8.0
			)
			theme.set_stylebox(state, variation, box)
		theme.set_stylebox(&"focus", variation, focus_ring(variation))
	# A chosen aircraft or loadout glows in cyan (the picture carries its indicator bar on the left).
	for variation: StringName in [CHOICE_BUTTON, CHOICE_BUTTON_SMALL, AIRCRAFT_BUTTON, AIRCRAFT_BUTTON_SMALL]:
		for state: StringName in [&"pressed", &"hover_pressed"]:
			var chosen: FrameStyleBox = _frame("%s_%s" % [variation, state], ["hangar_active", 80, 70, 24])
			set_margins(chosen, 24.0, 8.0)
			theme.set_stylebox(state, variation, chosen)
	for state: StringName in BUTTON_TINTS:
		theme.get_stylebox(state, AIRCRAFT_BUTTON).content_margin_left = BADGE_WIDTH
		theme.get_stylebox(state, AIRCRAFT_BUTTON).content_margin_right = 14.0
		(theme.get_stylebox(state, AIRCRAFT_BUTTON_SMALL) as FrameStyleBox).rim -= AIRCRAFT_ICON_INSET
		for variation: StringName in [UPGRADE_BUTTON, UPGRADE_BUTTON_SMALL]:
			theme.get_stylebox(state, variation).content_margin_left = 20.0
			theme.get_stylebox(state, variation).content_margin_right = LAMP_WIDTH
	# The longest role in Russian has to fit in one line.
	theme.set_font_size(&"font_size", AIRCRAFT_BUTTON, 22)
	theme.set_font_size(&"font_size", UPGRADE_BUTTON, 26)
	theme.set_constant(&"h_separation", UPGRADE_BUTTON, 2)
	theme.set_font_size(&"font_size", UPGRADE_BUTTON_SMALL, 20)
	theme.set_constant(&"h_separation", UPGRADE_BUTTON_SMALL, 2)
	theme.set_font_size(&"font_size", GOLD_BUTTON_SMALL, 22)
	theme.set_font_size(&"font_size", CHOICE_BUTTON_SMALL, 20)
	theme.set_type_variation(ICON_BUTTON, &"Button")
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		var empty: StyleBoxEmpty = StyleBoxEmpty.new()
		empty.resource_scene_unique_id = "screen_icon_%s" % state
		theme.set_stylebox(state, ICON_BUTTON, empty)
	theme.set_stylebox(&"focus", ICON_BUTTON, focus_ring(ICON_BUTTON))
	theme.set_constant(&"icon_max_width", ICON_BUTTON, 44)
	theme.set_color(&"icon_normal_color", ICON_BUTTON, Color(0.86, 0.88, 0.88, 1.0))
	theme.set_color(&"icon_hover_color", ICON_BUTTON, Color.WHITE)
	theme.set_color(&"icon_focus_color", ICON_BUTTON, Color.WHITE)
	theme.set_color(&"icon_pressed_color", ICON_BUTTON, GOLD_BRIGHT)


## Nodes of the campaign map: dark plates; the selected one (pressed) and the focused one are golden.
static func _map_nodes(theme: Theme) -> void:
	var type: StringName = UiTheme.MAP_NODE
	theme.set_font_size(&"font_size", type, 25)
	theme.set_constant(&"icon_max_width", type, 28)
	theme.set_constant(&"h_separation", type, 7)
	var gold: Array[StringName] = [&"pressed", &"hover_pressed", &"focus"]
	var states: Array[StringName] = BUTTON_TINTS.keys()
	states.append(&"focus")
	for state: StringName in states:
		var chosen: bool = state in gold
		var spec: Array = ["map_node_selected", 72, 66, 31] if chosen else BUTTON_FRAMES[type]
		var box: FrameStyleBox = _frame("map_node_%s" % state, spec)
		if not chosen:
			box.tint = BUTTON_TINTS[state]
		set_margins(box, 8.0, 6.0)
		theme.set_stylebox(state, type, box)
	for prefix: String in ["font", "icon"]:
		for state: String in ["pressed", "hover_pressed", "focus"]:
			theme.set_color(StringName("%s_%s_color" % [prefix, state]), type, Color(1.0, 0.9, 0.7, 1.0))


static func _small_parts(theme: Theme) -> void:
	theme.set_type_variation(BRACKETS, &"PanelContainer")
	var strip: BracketStyleBox = BracketStyleBox.new()
	strip.fill = Color(0.035, 0.055, 0.07, 0.75)
	strip.color = GOLD_BRIGHT
	strip.resource_scene_unique_id = "screen_brackets"
	set_margins(strip, 10.0, 3.0)
	theme.set_stylebox(&"panel", BRACKETS, strip)
	var line: StyleBoxLine = StyleBoxLine.new()
	line.color = LINE
	line.thickness = 2
	line.resource_scene_unique_id = "screen_line"
	theme.set_stylebox(&"separator", &"HSeparator", line)
	theme.set_constant(&"separation", &"HSeparator", 4)
	theme.set_type_variation(COLUMN, &"VBoxContainer")
	theme.set_constant(&"separation", COLUMN, 8)
	theme.set_type_variation(LOOSE_COLUMN, &"VBoxContainer")
	theme.set_constant(&"separation", LOOSE_COLUMN, 23)
	theme.set_type_variation(TITLE_BRACKET, &"PanelContainer")
	var bracket: BracketStyleBox = BracketStyleBox.new()
	bracket.color = GOLD
	bracket.left = false
	bracket.thickness = 4.0
	bracket.arm = 20.0
	bracket.resource_scene_unique_id = "screen_title_bracket"
	bracket.content_margin_right = 34.0
	theme.set_stylebox(&"panel", TITLE_BRACKET, bracket)
	theme.set_type_variation(WIDE_COLUMNS, &"HBoxContainer")
	theme.set_constant(&"separation", WIDE_COLUMNS, 58)
	theme.set_type_variation(ROW, &"HBoxContainer")
	theme.set_constant(&"separation", ROW, 12)
	theme.set_type_variation(TIGHT_COLUMN, &"VBoxContainer")
	theme.set_constant(&"separation", TIGHT_COLUMN, 4)
	theme.set_type_variation(STATS_GRID, &"GridContainer")
	theme.set_constant(&"h_separation", STATS_GRID, 20)
	theme.set_constant(&"v_separation", STATS_GRID, 4)
	theme.set_type_variation(BLEED_MARGIN, &"MarginContainer")
	theme.set_constant(&"margin_left", BLEED_MARGIN, -roundi(BLEED))
	theme.set_type_variation(LIST_MARGIN, &"MarginContainer")
	for side: StringName in [&"margin_left", &"margin_right", &"margin_top", &"margin_bottom"]:
		theme.set_constant(side, LIST_MARGIN, 20 if side == &"margin_left" else 8)
	theme.set_type_variation(LIST_PANEL, &"PanelContainer")
	var list: StyleBoxFlat = StyleBoxFlat.new()
	list.bg_color = Color(0.06, 0.09, 0.115, 0.88)
	list.border_color = Color(0.35, 0.43, 0.47, 0.6)
	list.border_width_right = 2
	list.border_width_bottom = 2
	list.corner_radius_bottom_right = 12
	list.expand_margin_left = UiTheme.SCREEN_MARGIN_PX - BLEED
	list.expand_margin_top = 4.0
	list.resource_scene_unique_id = "screen_list_panel"
	set_margins(list, 0.0, 16.0)
	list.content_margin_right = 14.0
	theme.set_stylebox(&"panel", LIST_PANEL, list)
	for on: bool in [false, true]:
		var lamp: StyleBoxFlat = StyleBoxFlat.new()
		lamp.bg_color = GOLD_BRIGHT if on else Color(0.05, 0.08, 0.1, 0.9)
		lamp.border_color = GOLD if on else Color(0.35, 0.42, 0.46, 0.9)
		lamp.set_border_width_all(2)
		lamp.set_corner_radius_all(4)
		lamp.shadow_color = Color(GOLD_BRIGHT, 0.35 if on else 0.0)
		lamp.shadow_size = 5 if on else 0
		lamp.resource_scene_unique_id = "screen_lamp_on" if on else "screen_lamp"
		theme.set_type_variation(LAMP_ON if on else LAMP, &"Panel")
		theme.set_stylebox(&"panel", LAMP_ON if on else LAMP, lamp)
	theme.set_type_variation(DOT, &"Panel")
	var dot: StyleBoxFlat = StyleBoxFlat.new()
	dot.bg_color = Color.WHITE
	dot.set_corner_radius_all(16)
	dot.resource_scene_unique_id = "screen_dot"
	theme.set_stylebox(&"panel", DOT, dot)
	theme.set_type_variation(STAT_BAR, &"ProgressBar")
	var groove: StyleBoxFlat = StyleBoxFlat.new()
	groove.bg_color = Color(0.05, 0.1, 0.14, 0.5)
	groove.border_color = Color(0.33, 0.47, 0.55, 0.9)
	groove.set_border_width_all(2)
	groove.set_corner_radius_all(4)
	groove.resource_scene_unique_id = "screen_stat_groove"
	theme.set_stylebox(&"background", STAT_BAR, groove)
	var fill: SegmentStyleBox = SegmentStyleBox.new()
	fill.color = Color(0.36, 0.76, 0.88, 1.0)
	fill.resource_scene_unique_id = "screen_stat_fill"
	theme.set_stylebox(&"fill", STAT_BAR, fill)


## Frame from [picture, horizontal border, vertical border, rim] in picture pixels.
static func _frame(id: String, spec: Array) -> FrameStyleBox:
	var art: String = spec[0]
	var box: FrameStyleBox = FrameStyleBox.new()
	box.texture = picture(art)
	box.units_per_pixel = UiTheme.MENU_DESIGN_SCALE
	box.border_left = spec[1]
	box.border_right = spec[1]
	box.border_top = spec[2]
	box.border_bottom = spec[2]
	box.rim = spec[3]
	box.resource_scene_unique_id = id.to_snake_case()
	return box


static func set_margins(box: StyleBox, horizontal: float, vertical: float) -> void:
	box.content_margin_left = horizontal
	box.content_margin_right = horizontal
	box.content_margin_top = vertical
	box.content_margin_bottom = vertical


static func focus_ring(variation: StringName) -> StyleBoxFlat:
	var ring: StyleBoxFlat = StyleBoxFlat.new()
	ring.draw_center = false
	ring.border_color = UiTheme.OBJECTIVE
	ring.set_border_width_all(3)
	ring.set_corner_radius_all(16)
	ring.corner_detail = 1
	ring.set_expand_margin_all(4)
	ring.resource_scene_unique_id = "%s_focus" % String(variation).to_snake_case()
	return ring
