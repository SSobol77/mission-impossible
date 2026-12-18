# SPDX-License-Identifier: GPL-2.0-only
## Shared menu for keyboard, gamepad and touch. Only one page owns focus.
extends Control

const FLIGHT_SANDBOX: String = "res://src/flight/flight_sandbox.tscn"
const DOGFIGHT_SANDBOX: String = "res://src/mission/dogfight_sandbox.tscn"
const BRIEFING: String = "res://src/ui/mission/briefing.tscn"
## First mission of the campaign (tutorial) until the campaign map exists (M5).
const DEFAULT_MISSION: String = "res://content/missions/m00/mission.tres"

var _return_button: Button

@onready var _logo: TextureRect = %Logo
@onready var _pages: CenterContainer = %Pages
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
@onready var _mission_button: Button = %MissionButton


func _ready() -> void:
	var version: String = str(ProjectSettings.get_setting("application/config/version", "0.0.0"))
	_version_label.text = "Sky Clans %s" % version
	for button: Button in [_test_flight_button, _dogfight_button, _mission_button, _help, _credits]:
		button.pressed.connect(UiSounds.play.bind(UiSounds.TAP))
	_test_flight_button.pressed.connect(_on_test_flight_pressed)
	_dogfight_button.pressed.connect(_on_dogfight_pressed)
	_mission_button.pressed.connect(open_briefing)
	_dogfight_setup.start_requested.connect(_on_dogfight_start)
	_dogfight_setup.closed.connect(_on_dogfight_closed)
	_dogfight_setup.visible = false
	_help.pressed.connect(_show_info.bind(_help))
	_credits.pressed.connect(_show_info.bind(_credits))
	_back.pressed.connect(_close_info)
	resized.connect(_layout_menu)
	_layout_menu()
	_mission_button.grab_focus()


func _layout_menu() -> void:
	var safe: Rect2 = TouchControls.safe_area_in_viewport(size, Vector2(DisplayServer.window_get_size()))
	if not OS.has_feature("mobile"):
		safe = Rect2(Vector2.ZERO, size)
	var stacked: bool = safe.size.x < 1500.0
	var art: Vector2 = (
		Vector2(safe.size.x, safe.size.y * 0.47)
		if stacked
		else Vector2(safe.size.x - maxf(820.0, safe.size.x * 0.45), safe.size.y)
	)
	_logo.position = safe.position
	_logo.size = art
	var offset: Vector2 = Vector2(0, art.y) if stacked else Vector2(art.x, 0)
	_pages.position = safe.position + offset
	_pages.size = safe.size - offset


func _show_info(source: Button) -> void:
	_return_button = source
	_actions.hide()
	_title.text = source.text
	if source == _credits:
		_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_body.text = (
			"Sky Clans • Ground & Air Warfare\n\n"
			+ tr("MENU_AUTHOR")
			+ "  Siergej Sobolewski\n© 2026 Siergej Sobolewski"
		)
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
	if _info.visible:
		_close_info()
		return true
	if _dogfight_setup.visible:
		_on_dogfight_closed()
		return true
	return false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") and _back_to_menu():
		get_viewport().set_input_as_handled()


func open_briefing() -> void:
	# Slot selection arrives with the continue screen. Never replace an unreadable save.
	var campaign: CampaignService = CampaignService.new()
	var err: Error = campaign.open_slot(SaveService, 1)
	if err != OK:
		_show_info(_mission_button)
		_body.text = "Campaign 1: " + error_string(err)
		return
	var params: Dictionary = {
		BriefingScreen.PARAMS_KEY: DEFAULT_MISSION,
		CampaignService.PARAM: campaign,
		AircraftUnlocks.UNLOCKS_KEY: campaign.snapshot().unlocked_aircraft,
	}
	SceneRouter.goto(BRIEFING, params)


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
