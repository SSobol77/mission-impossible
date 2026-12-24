# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## The three central valley chunks intersect the water sheet. Both meshes
## receive object shadows but must not project the coarse riverbed onto each other.
## The flat road ribbon (Border Skies maps) only receives shadows as well.
## With `terrain_casts_shadows` off (Act I maps, M5-11) no terrain chunk is drawn into the
## shadow map: the relief stays below 22 m, so this costs little and saves a shadow pass per chunk.
## `ground_material` (Act II-IV biome kits, M7-01) replaces the palette material on every Terrain*
## section, so the biome's splat ground shader draws the terrain; water and roads keep their own.
extends Node3D

@export var terrain_casts_shadows: bool = true
@export var ground_material: Material


func _ready() -> void:
	for section: Node in get_children():
		var is_terrain: bool = section.name.begins_with("Terrain")
		var receive_only: bool = section.name in [&"Water", &"Roads"] or section.name.begins_with("Terrain1")
		if not terrain_casts_shadows and is_terrain:
			receive_only = true
		for surface: Node in section.find_children("*", "MeshInstance3D", true, false):
			var mesh := surface as MeshInstance3D
			if receive_only:
				mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if is_terrain and ground_material != null:
				mesh.material_override = ground_material
