# SPDX-License-Identifier: GPL-2.0-only
## Aiming solution of the pilot's fixed gun for the gunsight (M8-10): which target the gun can be
## brought onto, how far the nose is off the lead direction, and whether a round fired now would hit.
## `pick` searches the target list (call it a few times per second), `update` refreshes the solution
## for the picked target (cheap, every frame). Read-only: never fires and never changes the gun.
class_name GunSight
extends RefCounted

enum Status {
	## No hostile aircraft or reachable ground target ahead.
	NO_TARGET = 0,
	## In range of the sight; turn until the pipper meets the reticle.
	OFF_AXIS = 1,
	## Lined up but too far away.
	FAR = 2,
	## Beyond the elevation limit of the gun: climb.
	CLIMB = 3,
	## Beyond the elevation limit of the gun: dive.
	DIVE = 4,
	## A round fired now meets the target.
	READY = 5,
}

## Smallest angle accepted as lined up when aim assist is off.
const MIN_TOLERANCE_DEG: float = 1.0

var target: CombatTarget
var status: Status = Status.NO_TARGET
## Turn needed to bring the nose onto the lead direction, radians on the ground plane (x, z);
## the same sign as Vector2.rotated.
var lead_offset: float = 0.0
## Ground distance to the target in metres.
var distance: float = 0.0
## Target height minus own height in metres.
var height_difference: float = 0.0


func clear() -> void:
	target = null
	status = Status.NO_TARGET
	lead_offset = 0.0
	distance = 0.0
	height_difference = 0.0


## Chooses the target: first the one the gun would hit with aim assist, then the best one ahead.
## Aircraft count at any height, ground targets only when the gun reaches them from here.
func pick(gun: GunController, muzzle: MuzzleState, targets: Array[CombatTarget]) -> void:
	var weapon: WeaponDef = gun.weapon
	target = AimSolver.pick_target(muzzle, muzzle.forward, weapon, weapon.aim_assist_cone_deg, weapon.range_m, targets)
	if target == null:
		var reach: float = weapon.range_m * GunController.LEAD_RANGE_FACTOR
		target = AimSolver.pick_target(
			muzzle, muzzle.forward, weapon, GunController.LEAD_CONE_DEG, reach, targets, true
		)


## Refreshes the solution for `target`; clears it when the target is gone or cannot be led.
func update(gun: GunController, muzzle: MuzzleState) -> void:
	if target == null or not target.is_alive():
		clear()
		return
	var weapon: WeaponDef = gun.weapon
	var offset: Vector2 = target.ground_pos - muzzle.origin
	var closing: Vector2 = target.velocity - muzzle.velocity
	var time: float = AimSolver.intercept_time(offset, closing, weapon.projectile_speed)
	var lead: Vector2 = offset + closing * time if time != INF else Vector2.ZERO
	if lead == Vector2.ZERO:
		clear()
		return
	distance = offset.length()
	lead_offset = muzzle.forward.angle_to(lead)
	var own_height: float = 0.0 if is_nan(muzzle.height) else muzzle.height
	height_difference = (0.0 if is_nan(target.height) else target.height) - own_height
	if not AimSolver.in_vertical_reach(weapon, muzzle.band, muzzle.height, target, time):
		status = Status.CLIMB if height_difference > 0.0 else Status.DIVE
	elif absf(rad_to_deg(lead_offset)) > tolerance_deg(gun):
		status = Status.OFF_AXIS
	elif distance > weapon.range_m:
		status = Status.FAR
	else:
		status = Status.READY


## Angle between nose and lead direction at which rounds hit: the assist cone, or without aim assist
## the angle the target covers.
func tolerance_deg(gun: GunController) -> float:
	if gun.aim_assist_enabled:
		return gun.weapon.aim_assist_cone_deg
	var reach: float = target.radius + gun.weapon.projectile_radius
	return maxf(rad_to_deg(atan2(reach, maxf(distance, 1.0))), MIN_TOLERANCE_DEG)
