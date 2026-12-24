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
const VALUE: StringName = &"FlightValueLabel"
const CAPTION: StringName = &"FlightCaptionLabel"
const COUNT: StringName = &"FlightCountLabel"
const WORD: StringName = &"FlightWordLabel"

const STRIP: StringName = &"FlightStrip"
## Small round metal button with a pictogram (wingman orders).
const ROUND: StringName = &"FlightRoundButton"
const LINES: StringName = &"FlightLines"
const TIGHT: StringName = &"FlightTightColumn"

## Label variation -> [size, colour, outline colour, outline size].
const LABELS: Dictionary[StringName, Array] = {
	LINE: [27, WHITE, DARK, 6],
	LINE_SMALL: [23, WHITE, DARK, 6],
	LINE_TINY: [19, WHITE, DARK, 5],
	CLOCK: [33, WHITE, DARK, 7],
	PROMPT: [38, GOLD, BROWN, 8],
	PROMPT_SMALL: [32, GOLD, BROWN, 7],
	PROMPT_TINY: [26, GOLD, BROWN, 6],
	VALUE: [26, WHITE, DARK, 6],
	CAPTION: [21, DIM, DARK, 5],
	COUNT: [30, WHITE, DARK, 6],
	WORD: [28, METAL, DARK, 0],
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
		theme.set_constant(&"line_spacing", variation, 0)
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
	theme.set_type_variation(TIGHT, &"VBoxContainer")
	theme.set_constant(&"separation", TIGHT, -8)
