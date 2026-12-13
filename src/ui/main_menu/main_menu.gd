# SPDX-License-Identifier: GPL-2.0-only
## Placeholder main menu (final screen: docs/assets/14-ui.md UI-SCR-MAIN, issue M5-09).
extends Control

const FLIGHT_SANDBOX: String = "res://src/flight/flight_sandbox.tscn"
const DOGFIGHT_SANDBOX: String = "res://src/mission/dogfight_sandbox.tscn"

@onready var _version_label: Label = %VersionLabel
@onready var _test_flight_button: Button = %TestFlightButton
@onready var _dogfight_button: Button = %DogfightButton
@onready var _dogfight_setup: DogfightSetup = %DogfightSetup


func _ready() -> void:
	var version: String = str(ProjectSettings.get_setting("application/config/version", "0.0.0"))
	_version_label.text = "Sky Clans %s" % version
	_test_flight_button.pressed.connect(_on_test_flight_pressed)
	_dogfight_button.pressed.connect(_on_dogfight_pressed)
	_dogfight_setup.start_requested.connect(_on_dogfight_start)
	_dogfight_setup.closed.connect(_on_dogfight_closed)
	_dogfight_setup.visible = false
	_test_flight_button.grab_focus()


func _on_test_flight_pressed() -> void:
	SceneRouter.goto(FLIGHT_SANDBOX)


func _on_dogfight_pressed() -> void:
	_dogfight_setup.visible = true
	_test_flight_button.visible = false
	_dogfight_button.visible = false
	_dogfight_setup.focus_start()


func _on_dogfight_closed() -> void:
	_dogfight_setup.visible = false
	_test_flight_button.visible = true
	_dogfight_button.visible = true
	_dogfight_button.grab_focus()


func _on_dogfight_start(params: Dictionary) -> void:
	SceneRouter.goto(DOGFIGHT_SANDBOX, {DogfightDirector.PARAMS_KEY: params})
