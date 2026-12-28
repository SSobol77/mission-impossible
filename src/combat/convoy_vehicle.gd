# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Convoy vehicle (truck, tank; M7-03 CONVOY HUNT, docs/05-campaign-missions.md §2): an unarmed
## ground target that drives along a LanePath3D at `GroundUnitDef.move_speed` and stops at the lane
## end, where the mission's exit area counts it as escaped (DestroyTargets `fail_area_marker`).
##
## Shares the structure scene layout (Model / Rubble pivots filled from the definition once, before
## pooling). The node itself never rotates: the Model and Rubble pivots turn with the heading and stand on the
## ground of the lane (`LaneBed`, M8-65), boats on the water, so the
## CombatTarget, muzzle origin and scorch decal stay in world axes. Movement runs in the fixed tick
## (after aircraft, before the pools), so rounds fired this tick meet the updated target.
class_name ConvoyVehicle
extends StructureSite

## Look-ahead used for the heading (metres along the lane).
const HEADING_LOOKAHEAD_M: float = 4.0

## Metres driven along the lane.
var distance_m: float = 0.0
## True once the vehicle has reached the lane end (it then stands still).
var arrived: bool = false

var _lane: LanePath3D
var _lane_length: float = 0.0
var _bed: LaneBed


## Starts driving `lane` from its first point. Called by the Spawner right after `activate()`. `bed` = the ground
## along the lane; null keeps the model at the height of the lane.
func follow(lane: LanePath3D, bed: LaneBed = null) -> void:
	_lane = lane
	_bed = bed
	_lane_length = lane.length() if lane != null else 0.0
	distance_m = 0.0
	arrived = _lane == null or _lane_length <= 0.0
	_place(Vector2.ZERO, true)
	reset_physics_interpolation()


func lane() -> LanePath3D:
	return _lane


func _physics_process(delta: float) -> void:
	if _lane == null or arrived or health.is_dead():
		return
	var before: Vector2 = ground_origin()
	distance_m = minf(distance_m + definition.move_speed * delta, _lane_length)
	arrived = distance_m >= _lane_length
	var after: Vector3 = _lane.position_at(distance_m)
	var velocity: Vector2 = (Vector2(after.x, after.z) - before) / delta if delta > 0.0 else Vector2.ZERO
	_place(Vector2.ZERO if arrived else velocity, false)


func _on_deactivated() -> void:
	_lane = null
	_bed = null
	arrived = false
	distance_m = 0.0


## Moves the node, target and muzzle to the lane position at `distance_m` and turns the pivots;
## `teleport` drops the swept motion from the previous position (spawn).
func _place(velocity: Vector2, teleport: bool) -> void:
	if _lane == null:
		return
	var at: Vector3 = _lane.position_at(distance_m)
	var ahead: Vector3 = _lane.position_at(minf(distance_m + HEADING_LOOKAHEAD_M, _lane_length))
	var behind: Vector3 = _lane.position_at(maxf(distance_m - HEADING_LOOKAHEAD_M, 0.0))
	var direction: Vector2 = Vector2(ahead.x - behind.x, ahead.z - behind.z)
	global_position = at
	var ground_pos: Vector2 = Vector2(at.x, at.z)
	_muzzle.origin = ground_pos
	_stand_at(at.y)
	if teleport:
		combat_target.reset(ground_pos, AltitudeBand.Band.LOW)
	else:
		combat_target.update(ground_pos, AltitudeBand.Band.LOW, velocity)
	if direction.length_squared() > 1e-6:
		# FlightModel heading convention: 0 = -Z, clockwise seen from above.
		yaw = wrapf(rad_to_deg(atan2(direction.x, -direction.y)), 0.0, 360.0)
	_hull_yaw = yaw
	var forward: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, -deg_to_rad(yaw))
	if _bed != null:
		_stand_model(_bed.pose(at, distance_m, forward))
	else:
		_stand_model(Transform3D(Basis.looking_at(forward), at))
