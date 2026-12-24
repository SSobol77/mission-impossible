# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Campaign end sequence (M7-05): the epilogue followed by the scrolling credits. Opened from the
## campaign map after the act-complete screen of the last act (M20 finale), and from nowhere else.
## The roll scrolls at SCROLL_SPEED units per second and ends on the main menu; Skip, Back / Esc /
## gamepad B, or the end of the roll leave it. Credits name the people and the third-party assets
## listed in ASSETS_LICENSES.md (aircraft model, OFL fonts, the engine).
class_name CreditsScreen
extends Control

## Emitted before every scene change (tests follow the flow through it).
signal navigation_requested(path: String)

const PATH: String = "res://src/ui/campaign/credits.tscn"
const MAIN_MENU: String = "res://src/ui/main_menu/main_menu.tscn"
const SCROLL_SPEED: float = 60.0
## Pause before the roll starts moving, so the epilogue can be read.
const HOLD_S: float = 6.0
## Sections: translated heading key, then plain lines (names are not translated).
const SECTIONS: Array[Array] = [
	[&"CREDITS_GAME", ["Skies of Clans", "CREDITS_RIGHTS"]],
	[&"CREDITS_DESIGN", ["SSobol77"]],
	[&"CREDITS_CODE", ["SSobol77", "Claude (Anthropic)"]],
	[
		&"CREDITS_ART",
		[
			"Procedural art tools in tools/ (sky_art, biome kits, maps)",
			"WWII Soviet Plane (Gonzalo Sánchez, CC BY 4.0, modified)",
		],
	],
	[&"CREDITS_AUDIO", ["Procedural sound library (tools/gen_sfx.py)"]],
	[
		&"CREDITS_FONTS",
		[
			"Inter (Rasmus Andersson, OFL-1.1)",
			"Rajdhani (Indian Type Foundry, OFL-1.1)",
			"JetBrains Mono (JetBrains, OFL-1.1)",
		],
	],
	[
		&"CREDITS_ENGINE",
		[
			"Godot Engine 4.8 (MIT)",
			"gdUnit4 (MIT)",
			"webrtc-native (MIT), plog (MIT)",
			"libdatachannel, libjuice (MPL-2.0)",
			"Mbed TLS (Apache-2.0)",
			"libsrtp, usrsctp (BSD-3-Clause)",
		],
	],
	[&"CREDITS_THANKS", ["CREDITS_THANKS_PLAYERS"]],
]

## False in tests: scene changes are only reported via `navigation_requested`.
var navigate: bool = true
var skip_button: Button
var roll: VBoxContainer
## Seconds since the screen opened (gameplay-independent presentation time).
var elapsed: float = 0.0

var _clip: Control
var _left: bool = false


func _ready() -> void:
	InputActions.install()
	Music.play_menu()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var backdrop: ColorRect = ColorRect.new()
	backdrop.color = UiKit.INK
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	var safe: SafeAreaMargin = SafeAreaMargin.new()
	add_child(safe)
	var column: VBoxContainer = UiKit.vbox()
	safe.add_child(column)
	_clip = Control.new()
	_clip.name = "Clip"
	_clip.clip_contents = true
	_clip.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_clip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(_clip)
	roll = UiKit.vbox()
	roll.name = "Roll"
	_clip.add_child(roll)
	_fill_roll()
	skip_button = UiKit.button(tr("CREDITS_SKIP"), leave, UiSounds.BACK)
	skip_button.name = "SkipButton"
	skip_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	column.add_child(skip_button)
	skip_button.grab_focus()
	_clip.resized.connect(_layout_roll)
	_layout_roll()


## Total scroll distance: the roll starts below the visible area and ends above it.
func roll_distance() -> float:
	return _clip.size.y + roll.get_combined_minimum_size().y


func _process(delta: float) -> void:
	elapsed += delta
	_layout_roll()
	if elapsed > HOLD_S and (elapsed - HOLD_S) * SCROLL_SPEED >= roll_distance():
		leave()


func _layout_roll() -> void:
	var width: float = minf(_clip.size.x, 900.0)
	roll.size = Vector2(width, roll.get_combined_minimum_size().y)
	var moved: float = maxf(elapsed - HOLD_S, 0.0) * SCROLL_SPEED
	# The epilogue sits at the top of the clip during the hold, then everything scrolls up.
	roll.position = Vector2((_clip.size.x - width) * 0.5, 0.0 - moved)


## Back to the main menu (once).
func leave() -> void:
	if _left:
		return
	_left = true
	navigation_requested.emit(MAIN_MENU)
	if navigate:
		SceneRouter.goto(MAIN_MENU)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(InputActions.PAUSE) or event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		leave()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		leave()


func _fill_roll() -> void:
	roll.add_child(UiKit.label(tr("CAMPAIGN_COMPLETE"), UiTheme.TITLE))
	var epilogue: Label = UiKit.label(tr("CAMPAIGN_EPILOGUE"))
	epilogue.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	epilogue.name = "Epilogue"
	roll.add_child(epilogue)
	for section: Array in SECTIONS:
		var heading: StringName = section[0]
		var lines: Array = section[1]
		roll.add_child(UiKit.label(tr(heading), UiTheme.HEADING))
		for line: Variant in lines:
			var text: String = str(line)
			var label: Label = UiKit.label(tr(text) if text.begins_with("CREDITS_") else text)
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			roll.add_child(label)
