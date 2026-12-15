# SPDX-License-Identifier: GPL-2.0-only
## The three central valley chunks intersect the water sheet. Both meshes
## receive object shadows but must not project the coarse riverbed onto each other.
extends Node3D


func _ready() -> void:
	for section: Node in get_children():
		if section.name == &"Water" or section.name.begins_with("Terrain1"):
			for surface: Node in section.find_children("*", "MeshInstance3D", true, false):
				var mesh := surface as MeshInstance3D
				mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
