# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Per-drone gameplay of one Aircraft (M4-11, rules in DroneDef). Owned by the Aircraft and stepped
## in its `_physics_process` right after the flight step and the CombatTarget refresh, so it sees
## this tick's positions. Area effects of jammers and recon drones are passive (DroneEffects reads
## `CombatTarget.drone`); the brain runs the watcher alert timer and the hornet contact test.
class_name DroneBrain
extends RefCounted

## A watcher raised its alert (radio cue, HUD, EventLog).
signal alerted(at: Vector2)
## A hornet hit `target` on contact and destroyed itself.
signal detonated(target: CombatTarget, applied: float)

var definition: DroneDef
var target: CombatTarget
## Watcher: seconds a hostile aircraft has been inside the spot radius without a break.
var spotting_s: float = 0.0


func _init(p_definition: DroneDef, p_target: CombatTarget) -> void:
	assert(p_definition != null and p_target != null, "DroneBrain needs a DroneDef and a CombatTarget")
	definition = p_definition
	target = p_target
	target.drone = definition
	target.alert_active = false


## Fresh life (spawn, respawn): no alert, no spotting time.
func reset() -> void:
	spotting_s = 0.0
	target.alert_active = false


## One gameplay tick. `node` is the drone (damage source of a hornet hit); `targets` the registry.
func update(delta: float, node: Node, targets: Array[CombatTarget]) -> void:
	if not target.is_alive():
		return
	match definition.kind:
		DroneDef.Kind.WATCHER:
			_update_watcher(delta, targets)
		DroneDef.Kind.HORNET:
			_update_hornet(node, targets)


func _update_watcher(delta: float, targets: Array[CombatTarget]) -> void:
	if target.alert_active:
		return
	if nearest_hostile_air(target, targets, definition.spot_radius_m) == null:
		spotting_s = 0.0
		return
	spotting_s += delta
	if spotting_s >= definition.alert_delay_s:
		target.alert_active = true
		EventLog.record(&"combat", {"event": "watcher_alert", "x": target.ground_pos.x, "z": target.ground_pos.y})
		alerted.emit(target.ground_pos)


## Contact with a hostile aircraft in the same band, else (in LOW) with a hostile ground unit.
func _update_hornet(node: Node, targets: Array[CombatTarget]) -> void:
	var me: Team.Faction = target.team()
	for t: CombatTarget in targets:
		if t == target or t.is_decoy or not t.is_alive() or not Team.is_hostile(me, t.team()):
			continue
		var reach: float = t.radius + definition.contact_radius_m
		if t.ground_pos.distance_squared_to(target.ground_pos) > reach * reach:
			continue
		var damage: float = 0.0
		if not t.is_ground and t.band == target.band:
			damage = definition.contact_damage
		elif t.is_ground and target.band == AltitudeBand.Band.LOW:
			damage = definition.ground_dive_damage
		if damage <= 0.0:
			continue
		var applied: float = t.health.apply_damage(DamageInfo.new(damage, DamageInfo.Type.EXPLOSIVE, me, node))
		# Self-destruct: environment damage (no killer, no kill credit).
		target.health.apply_damage(DamageInfo.new(target.health.max_hp * 10.0 + 1.0, DamageInfo.Type.EXPLOSIVE))
		detonated.emit(t, applied)
		return


## Nearest living hostile aircraft (not ground, not a decoy) to `from` within `radius`, else null.
static func nearest_hostile_air(from: CombatTarget, targets: Array[CombatTarget], radius: float) -> CombatTarget:
	var best: CombatTarget = null
	var best_sq: float = radius * radius
	var me: Team.Faction = from.team()
	for t: CombatTarget in targets:
		if t == from or t.is_ground or t.is_decoy or not t.is_alive() or not Team.is_hostile(me, t.team()):
			continue
		var d: float = t.ground_pos.distance_squared_to(from.ground_pos)
		if d <= best_sq:
			best_sq = d
			best = t
	return best


## Nearest living hostile ground unit to `from` within `radius`, else null.
static func nearest_hostile_ground(from: CombatTarget, targets: Array[CombatTarget], radius: float) -> CombatTarget:
	var best: CombatTarget = null
	var best_sq: float = radius * radius
	var me: Team.Faction = from.team()
	for t: CombatTarget in targets:
		if not t.is_ground or not t.is_alive() or not Team.is_hostile(me, t.team()):
			continue
		var d: float = t.ground_pos.distance_squared_to(from.ground_pos)
		if d <= best_sq:
			best_sq = d
			best = t
	return best
