# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Flames and smoke out of the exhausts while the engine of an aircraft with a `PowerPlant` catches (M8-88): a few puffs
## beside every propeller, or behind the nozzle of a jet. Uses effects that the pool has anyway.
class_name EngineStartFx
extends RefCounted

const PUFFS: int = 4
const PUFF_S: float = 0.09
const SIZE: float = 0.45
## Place of the exhaust stubs behind the propeller (m), and of the nozzle as a share of the span.
const BEHIND_PROPELLER: float = 1.1
const BEHIND_JET: float = 0.45

var aircraft: Aircraft

var _was_running: bool = true
var _left: int = 0
var _wait: float = 0.0


func _init(p_aircraft: Aircraft) -> void:
	aircraft = p_aircraft


func advance(pool: FxPool, delta: float) -> void:
	if not is_instance_valid(aircraft) or aircraft.flight == null or aircraft.flight.airframe == null:
		return
	var plant: PowerPlant = aircraft.flight.airframe.power_plant()
	if plant == null:
		return
	var is_running: bool = plant.is_running()
	if is_running and not _was_running and not aircraft.is_destroyed():
		_left = PUFFS
		_wait = 0.0
	_was_running = is_running
	if _left == 0:
		return
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = PUFF_S
	_left -= 1
	for at: Vector3 in exhausts(plant):
		pool.play_at(FxCatalog.MSL_LAUNCH, at, SIZE)


## Places of the exhausts in the world.
func exhausts(plant: PowerPlant) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var body: Basis = aircraft.global_basis.orthonormalized()
	if plant.is_jet:
		out.append(aircraft.global_position + body.z * aircraft.definition.airframe.span * BEHIND_JET)
		return out
	for propeller: PropellerVisual in aircraft.visual.propellers():
		# The far model has propellers of its own at the same places.
		var is_far: bool = propeller.blades.visibility_range_begin > 0.0
		if propeller.blades.is_inside_tree() and not is_far:
			out.append(propeller.blades.global_position + body.z * BEHIND_PROPELLER)
	return out
