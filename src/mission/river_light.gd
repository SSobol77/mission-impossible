# SPDX-License-Identifier: GPL-2.0-only
## The three central valley chunks intersect the water sheet. Both meshes
## receive object shadows but must not project the coarse riverbed onto each other.
## The flat road ribbon (Border Skies maps) only receives shadows as well.
## With `terrain_casts_shadows` off (Act I maps, M5-11) no terrain chunk is drawn into the
## shadow map: the relief stays below 22 m, so this costs little and saves a shadow pass per chunk.
extends Node3D

@export var terrain_casts_shadows: bool = true


func _ready() -> void:
	for section: Node in get_children():
		var receive_only: bool = section.name in [&"Water", &"Roads"] or section.name.begins_with("Terrain1")
		if not terrain_casts_shadows and section.name.begins_with("Terrain"):
			receive_only = true
		if receive_only:
			for surface: Node in section.find_children("*", "MeshInstance3D", true, false):
				var mesh := surface as MeshInstance3D
				mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
