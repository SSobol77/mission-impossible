# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
class_name CinematicShotDef
extends Resource
## One camera shot of a cinematic (M7-11, docs/assets/12-vfx-animation-video.md §6). The camera moves
## from `from_marker + from_offset` to `to_marker + to_offset` and looks from `look_marker + look_offset`
## to `look_to_marker + look_to_offset` over `duration_s`. Markers are map marker ids (`&""` = map
## origin), so the shot follows the terrain heights of the generated map. Shots are cuts: the next
## shot starts where its own `from` point is.

@export_range(0.0, 180.0, 0.1, "suffix:s") var start_s: float = 0.0
@export_range(0.5, 180.0, 0.1, "suffix:s") var duration_s: float = 5.0
@export var from_marker: StringName = &""
@export var from_offset: Vector3 = Vector3(0, 300, 300)
@export var to_marker: StringName = &""
@export var to_offset: Vector3 = Vector3(0, 300, 300)
@export var look_marker: StringName = &""
@export var look_offset: Vector3 = Vector3.ZERO
@export var look_to_marker: StringName = &""
@export var look_to_offset: Vector3 = Vector3.ZERO
@export_range(20.0, 100.0, 0.5, "suffix:°") var fov: float = 55.0
## Ease in and out (smoothstep) instead of a constant speed.
@export var smooth: bool = true


func end_s() -> float:
	return start_s + duration_s


func markers() -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in [from_marker, to_marker, look_marker, look_to_marker]:
		if id != &"" and not out.has(id):
			out.append(id)
	return out
