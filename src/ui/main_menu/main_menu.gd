# SPDX-License-Identifier: GPL-2.0-only
## Shared menu for keyboard, gamepad and touch. Only one page owns focus.
## M5-09: Continue resumes the last played save slot on the campaign map; Campaign opens the slot
## picker; Settings opens the settings tabs. The last row holds the language
## button (globe) and Exit. Multiplayer opens a notice until the network game exists.
class_name MainMenu
extends Control

## Emitted before every scene change (tests and probes follow the flow through it).
signal navigation_requested(path: String)
## Emitted when the player leaves the game with the Exit button.
signal exit_requested

## Largest logo size as shares of the screen width and height.
const LOGO_WIDTH: float = 0.38
const LOGO_HEIGHT: float = 0.78
## Horizontal scale of the logo picture (1.0 = as drawn). The owner finds the original too wide.
const LOGO_X_SCALE: float = 0.85
const FLIGHT_SANDBOX: String = "res://src/flight/flight_sandbox.tscn"
const DOGFIGHT_SANDBOX: String = "res://src/mission/dogfight_sandbox.tscn"

## False in tests: scene changes are only reported via `navigation_requested`.
var navigate: bool = true
## Settings node and slot storage (autoloads by default; tests replace them before `_ready`).
var settings_store: Node
var slot_store: SlotStore
var slot_picker: SlotPicker
var settings_panel: SettingsPanel
## Globe button with the language codes (M7-08); Exit stands beside it.
var language_picker: LanguagePicker

var _return_button: Button

@onready var _logo: TextureRect = %Logo
@onready var _pages: CenterContainer = %Pages
@onready var _pages_scroll: ScrollContainer = %PagesScroll
@onready var _actions: VBoxContainer = %Actions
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
	var version: String = str(ProjectSettings.get_setting("application/config/version", "0.0.0"))
	_version_label.text = "Sky Clans %s" % version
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
	_exit_button.reparent(language_picker.row, false)
	# Apple does not allow an app to close itself; players leave with the home gesture.
	_exit_button.visible = not OS.has_feature("ios")
	_exit_button.pressed.connect(exit_game)
	_multiplayer_button.pressed.connect(_show_info.bind(_multiplayer_button))
	# The settings tab shows the same choice: keep both in step.
	language_picker.language_chosen.connect(func(_tag: String) -> void: settings_panel.refresh())
	_dogfight_setup.start_requested.connect(_on_dogfight_start)
	_dogfight_setup.closed.connect(_on_dogfight_closed)
	_dogfight_setup.visible = false
	_help.pressed.connect(_show_info.bind(_help))
	_credits.pressed.connect(_show_info.bind(_credits))
	_back.pressed.connect(_close_info)
	resized.connect(_layout_menu)
	SafeArea.notifier().insets_changed.connect(_layout_menu)
	_layout_menu()
	_continue_button.visible = continue_slot() != 0
	(_continue_button if _continue_button.visible else _campaign_button).grab_focus()


func _layout_menu() -> void:
	var safe: Rect2 = SafeArea.rect_in(size, Vector2(DisplayServer.window_get_size()))
	# Side by side unless the screen is too narrow for art plus the 820-unit page column (portrait-like
	# windows); phones after UiScale are ~1500 × 675 units and keep the side layout.
	var stacked: bool = safe.size.x < 1300.0
	var art: Vector2 = (
		Vector2(safe.size.x, safe.size.y * 0.47)
		if stacked
		else Vector2(safe.size.x - maxf(820.0, safe.size.x * 0.45), safe.size.y)
	)
	var side: float = logo_side(safe.size, art)
	_logo.size = Vector2(side * LOGO_X_SCALE, side)
	_logo.position = safe.position + (art - _logo.size) * 0.5
	var offset: Vector2 = Vector2(0, art.y) if stacked else Vector2(art.x, 0)
	_pages_scroll.position = safe.position + offset
	_pages_scroll.size = safe.size - offset


## Height of the logo (its picture is square): a share of the screen, inside its `art` area.
static func logo_side(screen: Vector2, art: Vector2) -> float:
	return minf(minf(screen.x * LOGO_WIDTH, screen.y * LOGO_HEIGHT), minf(art.x, art.y))


func _show_info(source: Button) -> void:
	_return_button = source
	_actions.hide()
	_title.text = source.text
	if source == _credits:
		_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_body.text = (
			"Sky Clans • Ground & Air Warfare\n\n"
			+ tr("MENU_AUTHOR")
			+ "  Siergej Sobolewski\n© 2027 Siergej Sobolewski"
		)
	elif source == _multiplayer_button:
		_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_body.text = tr("MULTIPLAYER_SOON")
	else:
		_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		var sections: PackedStringArray = [
			tr("HELP_START"), tr("HELP_TOUCH"), tr("HELP_KEYS"), tr("HELP_PAD"), tr("HELP_RADAR")
		]
		_body.text = "\n\n".join(sections)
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
	if slot_picker.visible:
		_close_page(_campaign_button)
		return true
	if settings_panel.visible:
		_close_page(_settings_button)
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
	_actions.show()
	language_picker.refresh()
	_continue_button.visible = continue_slot() != 0
	return_to.grab_focus()


## Opens the campaign map on `slot` and remembers it for Continue. An unreadable save is reported
## here and never replaced.
func open_campaign(slot: int) -> void:
	var campaign: CampaignService = CampaignService.new()
	var err: Error = campaign.open_slot(slot_store, slot)
	if err != OK:
		slot_picker.hide()
		_show_info(_campaign_button)
		_body.text = tr("CAMPAIGN_LOAD_ERROR") % [slot, error_string(err)]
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
	_dogfight_setup.visible = true
	_actions.hide()
	_dogfight_setup.focus_start()


func _on_dogfight_closed() -> void:
	_dogfight_setup.visible = false
	_actions.show()
	_dogfight_button.grab_focus()


func _on_dogfight_start(params: Dictionary) -> void:
	SceneRouter.goto(DOGFIGHT_SANDBOX, {DogfightDirector.PARAMS_KEY: params})
