# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Shared menu for keyboard, gamepad and touch. Only one page owns focus.
## M5-09: Continue resumes the last played save slot on the campaign map; Campaign opens the slot
## picker; Settings opens the settings tabs. The last row holds the language
## button (globe) and Exit. Multiplayer opens its own screens (M9-06).
class_name MainMenu
extends Control

## Emitted before every scene change (tests and probes follow the flow through it).
signal navigation_requested(path: String)
## Emitted when the player leaves the game with the Exit button.
signal exit_requested

## Layout of the owner's design (M8-13, source_assets/ui/screens/ui_neu_menu_design.jpg) as shares of the
## screen: centre of the logo and of the button column, side of the square logo picture.
const LOGO_CENTER: Vector2 = Vector2(0.2728, 0.5036)
const COLUMN_CENTER_X: float = 0.776
const LOGO_HEIGHT: float = 0.7244
## Largest logo side as a share of the width (4:3 tablets), so that it never reaches the column.
const LOGO_WIDTH: float = 0.5
## Narrowest area for the pages beside the logo (settings, help, save slots).
const PAGE_WIDTH: float = 820.0
## Below this height (phones) rows move closer and the buttons shrink to the touch target.
const TIGHT_HEIGHT: float = 740.0
## Below this height (small phones) the ornament under the heading gives way and rows move closest.
const SMALL_HEIGHT: float = 640.0
## Narrower screens (portrait-like windows) put the logo above the buttons.
const SIDE_BY_SIDE_WIDTH: float = 1100.0
## Smallest distance of the button column from the right edge.
const COLUMN_MARGIN: float = 24.0
const HEADER_HEIGHT: float = 79.0
const HEADING_HEIGHT: float = 44.0
const FLIGHT_SANDBOX: String = "res://src/mission/test_flight.tscn"
const DOGFIGHT_SANDBOX: String = "res://src/mission/dogfight_sandbox.tscn"

## False in tests: scene changes are only reported via `navigation_requested`.
var navigate: bool = true
## Settings node and slot storage (autoloads by default; tests replace them before `_ready`).
var settings_store: Node
var slot_store: SlotStore
var slot_picker: SlotPicker
var settings_panel: SettingsPanel
var help_page: HelpPage
var credits_page: CreditsPage
## Globe button with the language codes (M7-08); Exit stands beside it.
var language_picker: LanguagePicker

var _return_button: Button
## Button -> height in the design (viewport units).
var _design_heights: Dictionary[Button, float] = {}

@onready var _logo: TextureRect = %Logo
@onready var _pages: CenterContainer = %Pages
@onready var _pages_scroll: ScrollContainer = %PagesScroll
@onready var _actions: VBoxContainer = %Actions
@onready var _header: Control = %Header
@onready var _ornament: TextureRect = %Ornament
@onready var _info: PanelContainer = %Info
@onready var _title: Label = %InfoTitle
@onready var _body: Label = %InfoBody
@onready var _help: Button = %HelpButton
@onready var _credits: Button = %CreditsButton
@onready var _back: Button = %BackButton
@onready var _version_label: Label = %VersionLabel
@onready var _test_flight_button: Button = %TestFlightButton
@onready var _dogfight_button: Button = %DogfightButton
@onready var _dogfight_setup: DogfightSetup = %DogfightSetup
@onready var _campaign_button: Button = %CampaignButton
@onready var _continue_button: Button = %ContinueButton
@onready var _settings_button: Button = %SettingsButton
@onready var _multiplayer_button: Button = %MultiplayerButton
@onready var _exit_button: Button = %ExitButton


func _ready() -> void:
	Music.play_menu()
	_version_label.text = version_text()
	if settings_store == null:
		settings_store = Settings
	if slot_store == null:
		slot_store = SaveService
	var buttons: Array[Button] = [
		_continue_button,
		_campaign_button,
		_multiplayer_button,
		_test_flight_button,
		_dogfight_button,
		_settings_button,
		_help,
		_credits,
		_exit_button
	]
	for button: Button in buttons:
		button.pressed.connect(UiSounds.play.bind(UiSounds.TAP))
	_test_flight_button.pressed.connect(_on_test_flight_pressed)
	_dogfight_button.pressed.connect(_on_dogfight_pressed)
	_continue_button.pressed.connect(continue_campaign)
	_campaign_button.pressed.connect(open_slot_picker)
	_settings_button.pressed.connect(open_settings)
	slot_picker = SlotPicker.new(slot_store)
	slot_picker.visible = false
	slot_picker.slot_chosen.connect(open_campaign)
	slot_picker.closed.connect(_close_page.bind(_campaign_button))
	_pages.add_child(slot_picker)
	settings_panel = SettingsPanel.new(settings_store)
	settings_panel.visible = false
	settings_panel.closed.connect(_close_page.bind(_settings_button))
	_pages.add_child(settings_panel)
	language_picker = LanguagePicker.new(settings_store)
	_actions.add_child(language_picker)
	_actions.move_child(language_picker, _version_label.get_index())
	language_picker.row.theme_type_variation = UiTheme.MENU_ROW
	language_picker.globe_button.theme_type_variation = UiTheme.MENU_GLOBE
	language_picker.globe_button.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for choice: Button in language_picker.buttons.values():
		choice.theme_type_variation = UiTheme.MENU_CHOICE
		choice.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_exit_button.reparent(language_picker.row, false)
	for button: Button in [language_picker.globe_button, _exit_button, _help, _settings_button, _credits]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_remember_heights(buttons)
	_design_heights[language_picker.globe_button] = UiKit.TOUCH_TARGET
	# Apple does not allow an app to close itself; players leave with the home gesture.
	_exit_button.visible = not OS.has_feature("ios")
	_exit_button.pressed.connect(exit_game)
	_multiplayer_button.pressed.connect(func() -> void: _go(MultiplayerScreen.PATH))
	# The settings tab shows the same choice: keep both in step.
	language_picker.language_chosen.connect(func(_tag: String) -> void: settings_panel.refresh())
	_dogfight_setup.start_requested.connect(_on_dogfight_start)
	_dogfight_setup.closed.connect(_on_dogfight_closed)
	_dogfight_setup.visible = false
	help_page = HelpPage.new()
	credits_page = CreditsPage.new()
	for page: InfoPage in [help_page, credits_page]:
		_pages.add_child(page)
	help_page.closed.connect(_close_page.bind(_help))
	credits_page.closed.connect(_close_page.bind(_credits))
	_help.pressed.connect(_open_page.bind(help_page))
	_credits.pressed.connect(_open_page.bind(credits_page))
	_back.pressed.connect(_close_info)
	resized.connect(_layout_menu)
	slot_picker.visibility_changed.connect(_layout_menu)
	_actions.visibility_changed.connect(_layout_menu)
	# The scroll area is never narrower than its page, and learns only later that a wide page has closed.
	_pages_scroll.minimum_size_changed.connect(_layout_menu, CONNECT_DEFERRED)
	SafeArea.notifier().insets_changed.connect(_layout_menu)
	_layout_menu()
	_continue_button.visible = continue_slot() != 0
	# Continue is already the golden button of the design: its focus ring appears with the first key press.
	if _continue_button.visible:
		_continue_button.grab_focus(true)
	else:
		_campaign_button.grab_focus()


## Line under the menu.
static func version_text() -> String:
	var title: String = "Skies of Clans Lite" if SlimBuild.is_active() else "Skies of Clans"
	return "%s v%s" % [title, str(ProjectSettings.get_setting("application/config/version", "0.0.0"))]


func _remember_heights(buttons: Array[Button]) -> void:
	for button: Button in buttons:
		_design_heights[button] = maxf(button.custom_minimum_size.y, UiKit.TOUCH_TARGET)


func _layout_menu() -> void:
	var safe: Rect2 = SafeArea.rect_in(size, Vector2(DisplayServer.window_get_size()))
	_fit_column(safe.size.y)
	# Side by side as in the design unless the screen is too narrow (portrait-like windows); phones
	# after UiScale are ~1500 × 675 units and keep the side layout.
	if safe.size.x < SIDE_BY_SIDE_WIDTH:
		var art: Rect2 = Rect2(safe.position, Vector2(safe.size.x, safe.size.y * 0.47))
		_place_logo(art.get_center(), minf(art.size.x, art.size.y))
		_pages_scroll.position = safe.position + Vector2(0, art.size.y)
		_pages_scroll.size = safe.size - Vector2(0, art.size.y)
		return
	# The save slots stand in the column of the menu; other pages take more room.
	var menu_open: bool = _actions.visible or slot_picker.visible
	var side: float = logo_side(safe.size)
	var center: Vector2 = safe.position + safe.size * LOGO_CENTER
	var pages: Rect2 = Rect2(safe.position, safe.size)
	if menu_open:
		var half: float = (
			maxf(_actions.custom_minimum_size.x, slot_picker.get_combined_minimum_size().x) * 0.5 + COLUMN_MARGIN
		)
		pages.position.x = safe.end.x - 2.0 * maxf(safe.size.x * (1.0 - COLUMN_CENTER_X), half)
	else:
		pages.position.x = safe.end.x - maxf(PAGE_WIDTH, safe.size.x * 0.45)
	pages.end.x = safe.end.x
	var free: float = pages.position.x - safe.position.x
	if not menu_open and center.x + side * 0.5 > pages.position.x:
		# A wide page is open on a narrow screen: the logo moves into the space that is left.
		side = minf(side, free)
		center.x = safe.position.x + free * 0.5
	_place_logo(center, side)
	_pages_scroll.position = pages.position
	_pages_scroll.size = pages.size


func _place_logo(center: Vector2, side: float) -> void:
	_logo.size = Vector2(side, side)
	_logo.position = center - _logo.size * 0.5


## Row heights and distances of the design where they fit, else the compact column.
func _fit_column(height: float) -> void:
	var tight: bool = height < TIGHT_HEIGHT
	_ornament.visible = height >= SMALL_HEIGHT
	_actions.theme_type_variation = UiTheme.MENU_COLUMN_TIGHT if tight else UiTheme.MENU_COLUMN
	if not _ornament.visible:
		_actions.theme_type_variation = UiTheme.MENU_COLUMN_SMALL
	_header.custom_minimum_size.y = HEADER_HEIGHT if _ornament.visible else HEADING_HEIGHT
	for button: Button in _design_heights:
		button.custom_minimum_size.y = UiKit.TOUCH_TARGET if tight else _design_heights[button]


## Side of the square logo picture on a `screen` (safe area).
static func logo_side(screen: Vector2) -> float:
	return minf(screen.y * LOGO_HEIGHT, screen.x * LOGO_WIDTH)


func _open_page(page: InfoPage) -> void:
	_actions.hide()
	page.open()


## Message page (a campaign that cannot be opened); Back returns to `source`.
func _show_info(source: Button, text: String) -> void:
	_return_button = source
	_actions.hide()
	_title.text = source.text
	_body.text = text
	_info.show()
	_back.grab_focus()


func _close_info() -> void:
	UiSounds.play(UiSounds.BACK)
	_info.hide()
	_actions.show()
	_return_button.grab_focus()


func _back_to_menu() -> bool:
	if language_picker.is_open():
		language_picker.close()
		return true
	if _info.visible:
		_close_info()
		return true
	if _dogfight_setup.visible:
		_on_dogfight_closed()
		return true
	for page: Array in [
		[slot_picker, _campaign_button],
		[settings_panel, _settings_button],
		[help_page, _help],
		[credits_page, _credits]
	]:
		var opened: Control = page[0]
		if opened.visible:
			if opened == slot_picker and slot_picker.step_back():
				return true
			var source: Button = page[1]
			_close_page(source)
			return true
	return false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") and _back_to_menu():
		get_viewport().set_input_as_handled()


## Slot that Continue resumes: the last played slot when it still holds a readable campaign, else 0.
func continue_slot() -> int:
	var slot: int = settings_store.call("get_value", &"general", &"last_slot")
	if slot < 1 or slot > 3:
		return 0
	return slot if slot_store.load_slot(slot) != null else 0


func continue_campaign() -> void:
	var slot: int = continue_slot()
	if slot != 0:
		open_campaign(slot)


func open_slot_picker() -> void:
	_actions.hide()
	slot_picker.refresh()
	slot_picker.show()
	slot_picker.focus_first()


func open_settings() -> void:
	_actions.hide()
	settings_panel.refresh()
	settings_panel.show()
	settings_panel.focus_first()


func _close_page(return_to: Button) -> void:
	UiSounds.play(UiSounds.BACK)
	slot_picker.hide()
	settings_panel.hide()
	help_page.hide()
	credits_page.hide()
	_actions.show()
	language_picker.refresh()
	_continue_button.visible = continue_slot() != 0
	return_to.grab_focus()


## Opens the campaign map on `slot` and remembers it for Continue. An unreadable save is reported
## here and never replaced. `side` = the clan chosen on the slot page; NEUTRAL keeps the saved one (Continue).
func open_campaign(slot: int, side: Team.Faction = Team.Faction.NEUTRAL) -> void:
	var campaign: CampaignService = CampaignService.new()
	var err: Error = campaign.open_slot(slot_store, slot)
	if err == OK and side != Team.Faction.NEUTRAL and side != campaign.side():
		err = campaign.choose_side(side)
	if err != OK:
		slot_picker.hide()
		_show_info(_campaign_button, tr("CAMPAIGN_LOAD_ERROR") % [slot, error_string(err)])
		return
	settings_store.call("set_value", &"general", &"last_slot", slot)
	_go(CampaignMap.PATH, {CampaignService.PARAM: campaign})


## Leaves the game (tests with `navigate` off only get the signal).
func exit_game() -> void:
	exit_requested.emit()
	if navigate:
		get_tree().quit()


func _go(path: String, params: Dictionary = {}) -> void:
	navigation_requested.emit(path)
	if navigate:
		SceneRouter.goto(path, params)


## Android back on the main menu leaves the game (quit_on_go_back is off for in-game screens).
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and is_inside_tree():
		if not _back_to_menu():
			get_tree().quit()


func _on_test_flight_pressed() -> void:
	SceneRouter.goto(FLIGHT_SANDBOX)


func _on_dogfight_pressed() -> void:
	_actions.hide()
	_dogfight_setup.open()
	_dogfight_setup.focus_start()


func _on_dogfight_closed() -> void:
	_dogfight_setup.visible = false
	_actions.show()
	_dogfight_button.grab_focus()


func _on_dogfight_start(params: Dictionary) -> void:
	SceneRouter.goto(DOGFIGHT_SANDBOX, {DogfightDirector.PARAMS_KEY: params})
