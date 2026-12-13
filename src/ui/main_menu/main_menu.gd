# SPDX-License-Identifier: GPL-2.0-only
## Placeholder main menu (final screen: docs/assets/14-ui.md UI-SCR-MAIN, issue M5-09).
extends Control

@onready var _version_label: Label = %VersionLabel


func _ready() -> void:
	var version: String = str(ProjectSettings.get_setting("application/config/version", "0.0.0"))
	_version_label.text = "Sky Clans %s" % version
