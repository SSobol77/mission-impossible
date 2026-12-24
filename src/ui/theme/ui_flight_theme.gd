# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Theme part of the flight controls and the mission HUD (M8-19, docs/assets/14-ui.md §4), rebuilt from the owner's
## picture: art cut out and drawn by `tools/gen_flight_hud_art.py`, Roboto Medium texts with a dark outline.
## `UiTheme.build()` calls `build()`. Sizes are viewport units of a phone 411 dp high (670 units).
class_name UiFlightTheme
extends RefCounted

const ART: String = "res://assets/ui/hud/ui_neu_hud_%s.png"

const WHITE: Color = Color(0.945, 0.957, 0.97, 1.0)
const DIM: Color = Color(0.66, 0.73, 0.78, 1.0)
const GOLD: Color = Color(0.985, 0.8, 0.42, 1.0)
const DARK: Color = Color(0.07, 0.11, 0.16, 1.0)
const BROWN: Color = Color(0.2, 0.12, 0.04, 1.0)
const CYAN: Color = Color(0.44, 0.855, 0.965, 1.0)
## Words on the metal buttons.
const METAL: Color = Color(0.76, 0.81, 0.845, 1.0)

## Objective line, and its smaller sizes for long texts.
const LINE: StringName = &"FlightLineLabel"
const LINE_SMALL: StringName = &"FlightLineSmallLabel"
const LINE_TINY: StringName = &"FlightLineTinyLabel"
const CLOCK: StringName = &"FlightClockLabel"
## Tutorial prompt, and its smaller sizes for long texts and narrow screens.
const PROMPT: StringName = &"FlightPromptLabel"
const PROMPT_SMALL: StringName = &"FlightPromptSmallLabel"
const PROMPT_TINY: StringName = &"FlightPromptTinyLabel"
## Texts of a flight on a phone: small, so that they do not cover the picture (M8-26).
const PHONE_PROMPT: StringName = &"PhonePromptLabel"
const PHONE_PROMPT_SMALL: StringName = &"PhonePromptSmallLabel"
const PHONE_WARNING: StringName = &"PhoneWarningLabel"
const PHONE_BANNER: StringName = &"PhoneBannerLabel"
const PHONE_LINE: StringName = &"PhoneLineLabel"
const PHONE_LINE_SMALL: StringName = &"PhoneLineSmallLabel"
const PHONE_RADIO: StringName = &"PhoneRadioLabel"
const VALUE: StringName = &"FlightValueLabel"
const CAPTION: StringName = &"FlightCaptionLabel"
const COUNT: StringName = &"FlightCountLabel"
const WORD: StringName = &"FlightWordLabel"
## Texts on the glass panels of the view behind the aircraft (M8-21): objectives, clock, values, radio and its speaker.
const PILOT_LINE: StringName = &"PilotLineLabel"
const PILOT_LINE_SMALL: StringName = &"PilotLineSmallLabel"
const PILOT_CLOCK: StringName = &"PilotClockLabel"
const PILOT_VALUE: StringName = &"PilotValueLabel"
const PILOT_RADIO: StringName = &"PilotRadioLabel"
## Radio line beside the touch controls, with close rows.
## Objectives on the glass panel and the gap between them.
const GLASS_LINES: StringName = &"GlassLines"
const GLASS_GAP: int = 14
const TOUCH_RADIO_SPACING: int = -6
const TOUCH_RADIO: StringName = &"TouchRadioLabel"
const PILOT_SPEAKER: StringName = &"PilotSpeakerLabel"

const STRIP: StringName = &"FlightStrip"
## Small round metal button with a pictogram (wingman orders).
const ROUND: StringName = &"FlightRoundButton"
## Glass panels: free on all sides, or lying on the top edge, the top right corner or the bottom edge of the screen.
const GLASS: StringName = &"FlightGlass"
const GLASS_TOP: StringName = &"FlightGlassTop"
const GLASS_TOP_RIGHT: StringName = &"FlightGlassTopRight"
const GLASS_BOTTOM: StringName = &"FlightGlassBottom"
## Panel container without a look of its own, and the thin line between two rows of a glass panel.
const BARE: StringName = &"FlightBare"
const RULE: StringName = &"FlightRule"
const LINES: StringName = &"FlightLines"
const TIGHT: StringName = &"FlightTightColumn"

## Label variation -> [size, colour, outline colour, outline size].
const LABELS: Dictionary[StringName, Array] = {
	LINE: [27, WHITE, DARK, 6],
	LINE_SMALL: [23, WHITE, DARK, 6],
	LINE_TINY: [19, WHITE, DARK, 5],
	PHONE_LINE: [18, WHITE, DARK, 5],
	PHONE_LINE_SMALL: [16, WHITE, DARK, 4],
	CLOCK: [33, WHITE, DARK, 7],
	PROMPT: [38, GOLD, BROWN, 8],
	PROMPT_SMALL: [32, GOLD, BROWN, 7],
	PROMPT_TINY: [26, GOLD, BROWN, 6],
	PHONE_PROMPT: [22, GOLD, BROWN, 5],
	PHONE_PROMPT_SMALL: [20, GOLD, BROWN, 5],
	PHONE_WARNING: [21, WHITE, DARK, 5],
	PHONE_BANNER: [36, WHITE, DARK, 7],
	VALUE: [26, WHITE, DARK, 6],
	CAPTION: [21, DIM, DARK, 5],
	COUNT: [30, WHITE, DARK, 6],
	WORD: [28, METAL, DARK, 0],
	PILOT_LINE: [22, WHITE, DARK, 3],
	PILOT_LINE_SMALL: [18, WHITE, DARK, 3],
	PILOT_CLOCK: [23, WHITE, DARK, 3],
	PILOT_VALUE: [21, WHITE, DARK, 3],
	PILOT_RADIO: [20, WHITE, DARK, 3],
	TOUCH_RADIO: [21, WHITE, DARK, 4],
	PHONE_RADIO: [18, WHITE, DARK, 4],
	PILOT_SPEAKER: [20, CYAN, DARK, 3],
}


static func picture(art: String) -> Texture2D:
	return load(ART % art) as Texture2D


static func build(theme: Theme, fonts: Dictionary[StringName, Font]) -> void:
	for variation: StringName in LABELS:
		var spec: Array = LABELS[variation]
		var size: int = spec[0]
		var color: Color = spec[1]
		var outline: Color = spec[2]
		var width: int = spec[3]
		theme.set_type_variation(variation, &"Label")
		theme.set_font(&"font", variation, fonts[&"menu"])
		theme.set_font_size(&"font_size", variation, size)
		theme.set_color(&"font_color", variation, color)
		theme.set_color(&"font_outline_color", variation, outline)
		theme.set_constant(&"outline_size", variation, width)
		theme.set_constant(
			&"line_spacing", variation, TOUCH_RADIO_SPACING if variation in [TOUCH_RADIO, PHONE_RADIO] else 0
		)
	theme.set_type_variation(STRIP, &"PanelContainer")
	var strip: StyleBoxTexture = StyleBoxTexture.new()
	strip.texture = picture("strip")
	strip.texture_margin_left = 12.0
	strip.texture_margin_top = 8.0
	strip.texture_margin_bottom = 8.0
	strip.content_margin_left = 14.0
	strip.content_margin_right = 64.0
	strip.content_margin_top = 5.0
	strip.content_margin_bottom = 5.0
	strip.resource_scene_unique_id = "flight_strip"
	theme.set_stylebox(&"panel", STRIP, strip)
	_build_glass(theme)
	theme.set_type_variation(ROUND, &"Button")
	for state: StringName in [&"normal", &"hover", &"pressed", &"focus", &"disabled"]:
		var plate: StyleBoxTexture = StyleBoxTexture.new()
		plate.texture = picture("touch_button")
		plate.set_content_margin_all(18.0)
		if state != &"normal" and state != &"disabled":
			plate.modulate_color = Color(1.35, 1.45, 1.5)
		plate.resource_scene_unique_id = "flight_round_%s" % state
		theme.set_stylebox(state, ROUND, plate)
	theme.set_type_variation(LINES, &"VBoxContainer")
	theme.set_constant(&"separation", LINES, 6)
	theme.set_type_variation(GLASS_LINES, &"VBoxContainer")
	theme.set_constant(&"separation", GLASS_LINES, GLASS_GAP)
	theme.set_type_variation(TIGHT, &"VBoxContainer")
	theme.set_constant(&"separation", TIGHT, -8)


static func _build_glass(theme: Theme) -> void:
	var panels: Dictionary[StringName, String] = {
		GLASS: "glass", GLASS_TOP: "glass_top", GLASS_TOP_RIGHT: "glass_top_right", GLASS_BOTTOM: "glass_bottom"
	}
	for variation: StringName in panels:
		theme.set_type_variation(variation, &"PanelContainer")
		var glass: StyleBoxTexture = StyleBoxTexture.new()
		glass.texture = picture(panels[variation])
		glass.set_texture_margin_all(20.0)
		glass.content_margin_left = 20.0
		glass.content_margin_right = 20.0
		glass.content_margin_top = 10.0
		glass.content_margin_bottom = 12.0
		glass.resource_scene_unique_id = "flight_%s" % panels[variation]
		theme.set_stylebox(&"panel", variation, glass)
	theme.set_type_variation(BARE, &"PanelContainer")
	var bare: StyleBoxEmpty = StyleBoxEmpty.new()
	bare.resource_scene_unique_id = "flight_bare"
	theme.set_stylebox(&"panel", BARE, bare)
	theme.set_type_variation(RULE, &"HSeparator")
	var rule: StyleBoxLine = StyleBoxLine.new()
	rule.color = Color(0.52, 0.64, 0.7, 0.55)
	rule.thickness = 2
	rule.resource_scene_unique_id = "flight_rule"
	theme.set_stylebox(&"separator", RULE, rule)
	theme.set_constant(&"separation", RULE, 3)
