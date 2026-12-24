# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## A looping sound requested from `AudioDirector` (engine, gun burst, wind, warning loop).
##
## The owner keeps the handle and updates `position`/`follow`, `volume_db` and `pitch_scale` freely;
## the director decides each frame whether the loop is audible (holds one of the 24 voices) or
## virtual (silent, keeps its parameters). `wanted` is the owner's request to play.
class_name AudioLoop
extends RefCounted

var stream: AudioStream
var priority: int = 0
var bus: StringName = &"SFX_World"
## false: non-positional (cockpit, UI); ignores position and distance.
var positional: bool = true
## Followed node (its global position is used when set and inside the tree).
var follow: Node3D
var position: Vector3 = Vector3.ZERO
var volume_db: float = 0.0
var pitch_scale: float = 1.0
var wanted: bool = false
## Voice slot index while audible, -1 while virtual. Managed by AudioDirector.
var slot: int = -1
## True once released; the director drops it.
var released: bool = false


func _init(p_stream: AudioStream, p_priority: int, p_bus: StringName, p_positional: bool) -> void:
	stream = p_stream
	priority = p_priority
	bus = p_bus
	positional = p_positional


func is_audible() -> bool:
	return slot >= 0


func world_position() -> Vector3:
	if follow != null and is_instance_valid(follow) and follow.is_inside_tree():
		return follow.global_position
	return position
