# SPDX-License-Identifier: GPL-2.0-only
## Placeholder main menu (final screen: docs/assets/14-ui.md UI-SCR-MAIN, issue M5-09).
extends Control

const FLIGHT_SANDBOX: String = "res://src/flight/flight_sandbox.tscn"

@onready var _version_label: Label = %VersionLabel
@onready var _test_flight_button: Button = %TestFlightButton


func _ready() -> void:
	var version: String = str(ProjectSettings.get_setting("application/config/version", "0.0.0"))
	_version_label.text = "Sky Clans %s" % version
	_test_flight_button.pressed.connect(_on_test_flight_pressed)
	_test_flight_button.grab_focus()


func _on_test_flight_pressed() -> void:
	SceneRouter.goto(FLIGHT_SANDBOX)
