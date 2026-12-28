# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Campaign end sequence (M7-05; report window of M8-20, source_assets/ui/screens/ui_neu_finale_design.webp).
## Opened from the campaign map after the act-complete screen of the last act (M20 finale), and from nowhere else.
## The report shows the epilogue and the game's rights; the plate beside them turns through the people and the
## third-party assets listed in ASSETS_LICENSES.md (aircraft model, OFL fonts, the engine), one line at a time.
## The last line, Skip, Back / Esc / gamepad B lead to the main menu.
class_name CreditsScreen
extends Control

## Emitted before every scene change (tests follow the flow through it).
signal navigation_requested(path: String)

const PATH: String = "res://src/ui/campaign/credits.tscn"
const MAIN_MENU: String = "res://src/ui/main_menu/main_menu.tscn"
## The first line stands longer, so that the epilogue can be read.
const HOLD_S: float = 12.0
const PAGE_S: float = 3.0
const FADE_S: float = 0.3
## Sections: translated heading key, then plain lines (names are not translated).
const SECTIONS: Array[Array] = [
	[&"CREDITS_DESIGN", ["Siergej Sobolewski"]],
	[&"CREDITS_CODE", ["Siergej Sobolewski", "Claude (Anthropic)"]],
	[
		&"CREDITS_ART",
		[
			"Procedural art tools in tools/ (sky_art, biome kits, maps)",
			"WWII Soviet Plane (Gonzalo Sánchez, CC BY 4.0, modified)",
			"Stylized WW1 Plane (AntijnvanderGun, CC BY 4.0, modified)",
			"Light aircraft (tevy.dev, CC0, modified)",
			"Big Terrain (Dogus, CC BY 4.0, modified)",
			"Death Valley - Terrain (artfromheath, CC BY 4.0, modified)",
			"Trees and bush Pack LOWPOLY (EFX, CC BY 4.0, modified)",
			"Tanks and gun turret (vinish.dev, CC BY 4.0, modified)",
			"Henschel Hs 123 (panzerowl, CC BY 4.0, modified)",
			"Tiger Tank Rig (Heinzelnisse, CC BY 4.0, modified)",
			"ISU-152 (cenobi, CC BY 4.0, modified)",
			"M1 Abrams Tank (Rico Cilliers, Guss, CC BY 3.0, modified)",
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
## Frame and title plate in pixels of the window art; role plate and Skip button in units.
const FRAME_WIDTH: float = 1772.0
const TITLE_WIDTH: float = 1290.0
const PLATE_HEIGHT: float = 146.0
const COMPACT_PLATE_HEIGHT: float = 92.0
const ROLE_WIDTH: float = 340.0
const ROLE_HEIGHT: float = 108.0
const SKIP_WIDTH: float = 304.0

## False in tests: scene changes are only reported via `navigation_requested`.
var navigate: bool = true
var skip_button: Button
var epilogue: Label
## Heading and line of the role plate.
var role: Label
var person: Label
var page: int = 0
## Seconds since the screen opened (gameplay-independent presentation time).
var elapsed: float = 0.0

var _compact: bool = false
var _role_text: Control
var _left: bool = false


## Every line of the role plate with its heading, in order.
static func pages() -> Array[PackedStringArray]:
	var out: Array[PackedStringArray] = []
	for section: Array in SECTIONS:
		var heading: StringName = section[0]
		var lines: Array = section[1]
		for line: String in lines:
			out.append(PackedStringArray([String(heading), line]))
	return out


## Time from the opening of the screen to the main menu.
static func duration() -> float:
	return HOLD_S + PAGE_S * (pages().size() - 1)


func _ready() -> void:
	InputActions.install()
	Music.play_menu()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_compact = UiScreenTheme.is_compact(get_viewport_rect().size)
	add_child(UiScreenTheme.backdrop("menu_skin"))
	add_child(MenuFire.new())
	var window: MenuWindow = MenuWindow.new(MenuWindow.Style.OPEN, _compact)
	window.title_width = TITLE_WIDTH
	window.frame_width = FRAME_WIDTH
	window.side = 66.0
	window.close_wings = true
	window.set_title("CAMPAIGN_COMPLETE")
	window.set_star(true)
	window.set_tab("CAMPAIGN_REPORT", "finale_tab")
	window.foot = MenuWindow.COMPACT_OPEN_FOOT
	window.set_content(_report())
	window.actions.add_child(_game_plate())
	window.actions.add_child(_over_marks(_role_plate(), "role_marks"))
	skip_button = DialogButton.make(
		"CREDITS_SKIP", leave, UiSounds.BACK, UiDialogTheme.GOLD_ROW, "chevrons_right", "play"
	)
	skip_button.name = "SkipButton"
	skip_button.custom_minimum_size = Vector2(SKIP_WIDTH, UiKit.TOUCH_TARGET if _compact else 84.0)
	window.actions.add_child(_over_marks(skip_button, "skip_marks", true))
	add_child(window)
	show_page(0)
	skip_button.grab_focus(true)


func _process(delta: float) -> void:
	elapsed += delta
	if elapsed >= duration():
		leave()
		return
	var next: int = 0 if elapsed < HOLD_S else 1 + int((elapsed - HOLD_S) / PAGE_S)
	if next != page:
		show_page(next)
	var since: float = elapsed if page == 0 else fmod(elapsed - HOLD_S, PAGE_S)
	_role_text.modulate.a = clampf(since / FADE_S, 0.0, 1.0)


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


func show_page(index: int) -> void:
	page = index
	var entry: PackedStringArray = pages()[index]
	role.text = entry[0]
	person.text = entry[1]
	# Names stand in the size of the picture, long lines of the asset list in a smaller one.
	var variation: StringName = UiReportTheme.NAME if entry[1].length() <= 20 else UiReportTheme.ASSET
	person.theme_type_variation = UiScreenTheme.small(variation, _compact)


func _report() -> PanelContainer:
	epilogue = _line("CAMPAIGN_EPILOGUE", UiReportTheme.EPILOGUE)
	epilogue.name = "Epilogue"
	epilogue.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	epilogue.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return _plate(UiReportTheme.REPORT_BOX, epilogue)


func _game_plate() -> PanelContainer:
	var column: VBoxContainer = UiKit.vbox(UiReportTheme.PLATE_TEXT)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	var top: HBoxContainer = UiKit.hbox(UiScreenTheme.ROW)
	top.add_child(_line("CREDITS_GAME", UiReportTheme.ROLE))
	var wing: Texture2D = UiScreenTheme.picture("icon_finale_wing")
	top.add_child(UiScreenTheme.image(wing, wing.get_size() * UiDialogTheme.PAGE_SCALE * (0.6 if _compact else 0.9)))
	column.add_child(top)
	column.add_child(_line("Skies of Clans", UiReportTheme.NAME))
	column.add_child(_line("CREDITS_RIGHTS", UiReportTheme.RIGHTS))
	var plate: PanelContainer = _plate(UiReportTheme.GAME_PLATE, column)
	plate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	plate.custom_minimum_size.y = COMPACT_PLATE_HEIGHT if _compact else PLATE_HEIGHT
	return plate


func _role_plate() -> PanelContainer:
	var row: HBoxContainer = UiKit.hbox(UiScreenTheme.ROW)
	var rank: Texture2D = UiScreenTheme.picture("icon_finale_rank")
	row.add_child(UiScreenTheme.image(rank, rank.get_size() * UiDialogTheme.PAGE_SCALE * (0.75 if _compact else 1.0)))
	var column: VBoxContainer = UiKit.vbox(UiReportTheme.PLATE_TEXT)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	role = _line("", UiReportTheme.ROLE)
	person = _line("", UiReportTheme.NAME)
	column.add_child(role)
	column.add_child(person)
	row.add_child(column)
	_role_text = column
	var plate: PanelContainer = _plate(UiReportTheme.ROLE_PLATE, row)
	# Fixed size: the plates must not move when the line changes.
	plate.custom_minimum_size = Vector2(ROLE_WIDTH, 0.0 if _compact else ROLE_HEIGHT)
	return plate


## `content` with the marks printed on the metal beside it; phones have no room for them.
func _over_marks(content: Control, art: String, marks_first: bool = false) -> Control:
	if _compact:
		content.size_flags_vertical = Control.SIZE_SHRINK_END if marks_first else Control.SIZE_FILL
		return content
	var column: VBoxContainer = UiKit.vbox(UiReportTheme.PLATE_TEXT)
	column.alignment = BoxContainer.ALIGNMENT_END if marks_first else BoxContainer.ALIGNMENT_BEGIN
	var picture: Texture2D = UiScreenTheme.picture(art)
	var marks: TextureRect = UiScreenTheme.image(picture, picture.get_size() * UiDialogTheme.PAGE_SCALE)
	marks.custom_minimum_size.x = 0.0
	column.add_child(content)
	column.add_child(marks)
	if marks_first:
		column.move_child(marks, 0)
	return column


func _line(key: String, variation: StringName) -> Label:
	return UiScreenTheme.label(key, UiScreenTheme.small(variation, _compact))


func _plate(variation: StringName, content: Control) -> PanelContainer:
	var plate: PanelContainer = PanelContainer.new()
	plate.theme_type_variation = UiScreenTheme.small(variation, _compact)
	plate.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	plate.add_child(content)
	return plate
