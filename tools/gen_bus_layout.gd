# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Writes `res://default_bus_layout.tres` from `AudioDirector.ensure_buses()` (one source of truth).
## Usage: godot --headless --path . -s tools/gen_bus_layout.gd
extends SceneTree

const OUT: String = "res://default_bus_layout.tres"


func _initialize() -> void:
	var director: GDScript = load("res://src/core/audio_director.gd")
	director.call(&"ensure_buses")
	var err: Error = ResourceSaver.save(AudioServer.generate_bus_layout(), OUT)
	print("wrote %s: %s" % [OUT, error_string(err)])
	quit(0 if err == OK else 1)
