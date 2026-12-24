# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Area effects of living drones (M4-11, rules in DroneDef), read from the shared target registry
## (`ProjectilePool.targets()`): no extra registry, no per-frame allocation. Every query is a linear
## scan over the registered targets, which is cheap at mission scale (< 200 targets).
class_name DroneEffects
extends RefCounted


## Lock-time multiplier for a seeker of `team` at `origin`: the largest `lock_time_factor` of a
## living hostile jammer within its `jam_radius_m`, else 1.
static func lock_time_factor(origin: Vector2, team: Team.Faction, targets: Array[CombatTarget]) -> float:
	var factor: float = 1.0
	for t: CombatTarget in targets:
		var def: DroneDef = t.drone
		if def == null or def.kind != DroneDef.Kind.JAMMER or not t.is_alive():
			continue
		if not Team.is_hostile(team, t.team()):
			continue
		if t.ground_pos.distance_squared_to(origin) <= def.jam_radius_m * def.jam_radius_m:
			factor = maxf(factor, def.lock_time_factor)
	return factor


## True when a living hostile jammer covers `origin` (radar noise for `team`).
static func is_jammed(origin: Vector2, team: Team.Faction, targets: Array[CombatTarget]) -> bool:
	return lock_time_factor(origin, team, targets) > 1.0


## Accuracy multiplier for a shooter of `team` at `origin`: 1 + the largest `accuracy_bonus` of a
## living same-team watcher whose alert is active and whose `alert_radius_m` covers the shooter.
## Shooters divide their random aim error by it.
static func accuracy_factor(origin: Vector2, team: Team.Faction, targets: Array[CombatTarget]) -> float:
	var factor: float = 1.0
	for t: CombatTarget in targets:
		var def: DroneDef = t.drone
		if def == null or def.kind != DroneDef.Kind.WATCHER or not t.alert_active or not t.is_alive():
			continue
		if t.team() != team or team == Team.Faction.NEUTRAL:
			continue
		if t.ground_pos.distance_squared_to(origin) <= def.alert_radius_m * def.alert_radius_m:
			factor = maxf(factor, 1.0 + def.accuracy_bonus)
	return factor


## True when a living recon drone of `team` has `point` within its `reveal_radius_m`.
static func revealed_by_recon(point: Vector2, team: Team.Faction, targets: Array[CombatTarget]) -> bool:
	for t: CombatTarget in targets:
		var def: DroneDef = t.drone
		if def == null or def.kind != DroneDef.Kind.RECON or not t.is_alive() or t.team() != team:
			continue
		if t.ground_pos.distance_squared_to(point) <= def.reveal_radius_m * def.reveal_radius_m:
			return true
	return false
