# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
class_name CinematicActorDef
extends Resource
## A model that moves along a path during a cinematic (M7-11): aircraft flying past, tanks crossing a
## river. The path is either a map lane (`lane`, a LanePath3D marker id) or a list of points
## (`markers[i] + offsets[i]`). The actor moves at constant speed from `start_s` for `duration_s`,
## facing its direction of travel (models face -Z). `count` copies fly in formation: copy `i` is
## placed at `formation * i` in the actor's own frame (x right, y up, z back), mirrored left/right.

@export var model: PackedScene
## Further models: the copies of the formation take turns (a column of different vehicles).
@export var more_models: Array[PackedScene] = []
@export var lane: StringName = &""
## Follow the lane from its last point to its first.
@export var reverse: bool = false
## Offset added to every lane point (e.g. lift an aircraft above a road).
@export var lane_offset: Vector3 = Vector3.ZERO
@export var markers: Array[StringName] = []
@export var offsets: PackedVector3Array = PackedVector3Array()
@export_range(0.0, 180.0, 0.1, "suffix:s") var start_s: float = 0.0
@export_range(0.5, 180.0, 0.1, "suffix:s") var duration_s: float = 10.0
@export_range(1, 8) var count: int = 1
@export var formation: Vector3 = Vector3(30, 0, 30)
@export_range(0.1, 10.0, 0.05) var scale: float = 1.0
## Hidden before `start_s` and after the end of the path.
@export var hide_outside: bool = true


func model_of(copy: int) -> PackedScene:
	var place: int = copy % (more_models.size() + 1)
	return model if place == 0 else more_models[place - 1]


func end_s() -> float:
	return start_s + duration_s


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if model == null or more_models.has(null):
		errors.append("CinematicActorDef: model is missing")
	if lane == &"" and markers.size() < 2:
		errors.append("CinematicActorDef: needs a lane or at least two path points")
	if lane == &"" and offsets.size() != markers.size():
		errors.append("CinematicActorDef: offsets (%d) must match markers (%d)" % [offsets.size(), markers.size()])
	return errors


## Offset of formation copy `index` in the actor frame (x right, y up, z back).
func slot_offset(index: int) -> Vector3:
	if index == 0:
		return Vector3.ZERO
	var rank: int = (index + 1) / 2
	var side: float = -1.0 if index % 2 == 1 else 1.0
	return Vector3(formation.x * side * rank, formation.y * rank, formation.z * rank)
