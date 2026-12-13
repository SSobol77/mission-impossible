# SPDX-License-Identifier: GPL-2.0-only
## Placeholder main menu (final screen: docs/assets/14-ui.md UI-SCR-MAIN, issue M5-09).
extends Control

const FLIGHT_SANDBOX: String = "res://src/flight/flight_sandbox.tscn"
const DOGFIGHT_SANDBOX: String = "res://src/mission/dogfight_sandbox.tscn"
const BRIEFING: String = "res://src/ui/mission/briefing.tscn"
## Until the campaign map (M5) the menu offers the template mission.
## First mission of the campaign (tutorial) until the campaign map exists (M5).
const DEFAULT_MISSION: String = "res://content/missions/m00/mission.tres"

@onready var _version_label: Label = %VersionLabel
@onready var _test_flight_button: Button = %TestFlightButton
@onready var _dogfight_button: Button = %DogfightButton
@onready var _dogfight_setup: DogfightSetup = %DogfightSetup
@onready var _mission_button: Button = %MissionButton


func _ready() -> void:
	var version: String = str(ProjectSettings.get_setting("application/config/version", "0.0.0"))
	_version_label.text = "Sky Clans %s" % version
	for button: Button in [_test_flight_button, _dogfight_button, _mission_button]:
		button.pressed.connect(UiSounds.play.bind(UiSounds.TAP))
	_test_flight_button.pressed.connect(_on_test_flight_pressed)
	_dogfight_button.pressed.connect(_on_dogfight_pressed)
	_mission_button.pressed.connect(open_briefing)
	_dogfight_setup.start_requested.connect(_on_dogfight_start)
	_dogfight_setup.closed.connect(_on_dogfight_closed)
	_dogfight_setup.visible = false
	_mission_button.grab_focus()


func open_briefing() -> void:
	SceneRouter.goto(BRIEFING, {BriefingScreen.PARAMS_KEY: DEFAULT_MISSION})


## Android back on the main menu leaves the game (quit_on_go_back is off for in-game screens).
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and is_inside_tree():
		get_tree().quit()


func _on_test_flight_pressed() -> void:
	SceneRouter.goto(FLIGHT_SANDBOX)


func _on_dogfight_pressed() -> void:
	_dogfight_setup.visible = true
	_test_flight_button.visible = false
	_dogfight_button.visible = false
	_mission_button.visible = false
	_dogfight_setup.focus_start()


func _on_dogfight_closed() -> void:
	_dogfight_setup.visible = false
	_test_flight_button.visible = true
	_dogfight_button.visible = true
	_mission_button.visible = true
	_dogfight_button.grab_focus()


func _on_dogfight_start(params: Dictionary) -> void:
	SceneRouter.goto(DOGFIGHT_SANDBOX, {DogfightDirector.PARAMS_KEY: params})
