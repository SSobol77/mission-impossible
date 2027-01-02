# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Allied AI wingmen of the player (M4-06, docs/04-aircraft-units.md §2): 1–2 aircraft flown by
## AiInputSource in wingman mode, holding formation slots beside the leader and obeying commands.
##
## - Slots: wingman 1 right-behind, wingman 2 left-behind, `formation_spacing_m` of the profile.
## - `command()` is the explicit command method the HUD radial / keys call (docs/03-architecture.md
##   §2 rule 4). ATTACK_TARGET uses `player_target()`: the leader's missile lock, else the hostile
##   unit (air or ground) closest to the leader's nose within TARGET_CONE_DEG and TARGET_RANGE_M.
## - Wingmen are created once at mission load (no instantiation in combat) and are registered with
##   the combat session, the projectile pool and CombatFx like any aircraft.
class_name WingmanSquad
extends Node

signal command_issued(command: AiInputSource.Command, target: CombatTarget)
signal wingman_lost(wingman: Aircraft)

const AIRCRAFT_SCENE: PackedScene = preload("res://src/flight/aircraft.tscn")
## Commanded target pick: cone around the leader's nose and range (targeting UX, not balance).
const TARGET_CONE_DEG: float = 30.0
const TARGET_RANGE_M: float = 1500.0

var leader: Aircraft
var wingmen: Array[Aircraft] = []
var pilots: Array[AiInputSource] = []
var command: AiInputSource.Command = AiInputSource.Command.COVER


## Creates `count` (0..2) wingmen of `def` flown with `profile` next to `p_leader`, children of
## `unit_parent`. Pools, session and FX are taken from `sandbox` when given.
func setup(
	p_leader: Aircraft,
	def: AircraftDef,
	profile: AiProfileDef,
	count: int,
	unit_parent: Node,
	rng: RandomNumberGenerator,
	sandbox: FlightSandbox = null
) -> void:
	assert(p_leader != null and def != null and profile != null, "WingmanSquad.setup needs leader, def, profile")
	leader = p_leader
	for i: int in clampi(count, 0, 2):
		var side: float = 1.0 if i == 0 else -1.0
		var offset: Vector2 = Vector2(side * profile.formation_spacing_m, profile.formation_spacing_m)
		var wingman: Aircraft = AIRCRAFT_SCENE.instantiate()
		wingman.definition = AiTuningDef.wingman(def)
		wingman.name = "Wingman%d" % (i + 1)
		if sandbox != null:
			wingman.mission_bounds = leader.mission_bounds
		unit_parent.add_child(wingman)
		wingman.flight.terrain = leader.flight.terrain
		var slot: Vector2 = _slot_position(offset)
		wingman.place(slot, leader.flight.heading, leader.flight.effective_band())
		if leader.flight.position.y > leader.band_heights.high_height:
			wingman.lift_to(leader.flight.position.y)
		wingman.flight.speed = leader.flight.felt_speed
		if sandbox != null:
			wingman.projectile_pool = sandbox.projectile_pool
			wingman.missile_pool = sandbox.missile_pool
			wingman.bomb_pool = sandbox.bomb_pool
			sandbox.projectile_pool.register_target(wingman.combat_target)
			if sandbox.combat_session != null:
				sandbox.combat_session.register_unit(wingman, wingman.health)
			if sandbox.combat_fx != null:
				sandbox.combat_fx.watch_aircraft(wingman)
		var pilot: AiInputSource = AiInputSource.new(wingman, profile, rng)
		pilot.follow(leader, offset)
		wingman.input_source = pilot
		wingman.health.died.connect(_on_wingman_died.bind(wingman))
		wingmen.append(wingman)
		pilots.append(pilot)


func alive_count() -> int:
	var n: int = 0
	for w: Aircraft in wingmen:
		if is_instance_valid(w) and not w.health.is_dead():
			n += 1
	return n


## Orders every living wingman. ATTACK_TARGET without a target falls back to COVER.
func command_all(p_command: AiInputSource.Command) -> AiInputSource.Command:
	var target: CombatTarget = null
	if p_command == AiInputSource.Command.ATTACK_TARGET:
		target = player_target()
		if target == null:
			p_command = AiInputSource.Command.COVER
	command = p_command
	for i: int in pilots.size():
		if is_instance_valid(wingmen[i]) and not wingmen[i].health.is_dead():
			pilots[i].order(p_command, target)
	command_issued.emit(p_command, target)
	return p_command


## The leader's current target: its missile lock candidate, else the hostile unit nearest to the
## nose within TARGET_CONE_DEG and TARGET_RANGE_M (air or ground); null when there is none.
func player_target() -> CombatTarget:
	if leader == null or leader.projectile_pool == null:
		return null
	var launcher: MissileLauncher = leader.missile_launcher
	if launcher != null and launcher.tracker.candidate != null and launcher.tracker.candidate.is_alive():
		return launcher.tracker.candidate
	var me: CombatTarget = leader.combat_target
	var nose: Vector2 = Vector2(leader.flight.forward().x, leader.flight.forward().z)
	var best: CombatTarget = null
	var best_angle: float = TARGET_CONE_DEG
	for t: CombatTarget in leader.projectile_pool.targets():
		if t == me or not t.is_alive() or not Team.is_hostile(leader.definition.team, t.team()):
			continue
		var rel: Vector2 = t.ground_pos - me.ground_pos
		if rel.length() > TARGET_RANGE_M or rel == Vector2.ZERO:
			continue
		var angle: float = AimSolver.angle_between_deg(nose, rel)
		if angle <= best_angle:
			best_angle = angle
			best = t
	return best


## Largest distance of a living wingman from its formation slot (tests, debug overlay).
func max_slot_error() -> float:
	var worst: float = 0.0
	for i: int in pilots.size():
		if is_instance_valid(wingmen[i]) and not wingmen[i].health.is_dead():
			worst = maxf(worst, wingmen[i].combat_target.ground_pos.distance_to(pilots[i].formation_slot()))
	return worst


func _slot_position(offset: Vector2) -> Vector2:
	var h: float = deg_to_rad(leader.flight.heading)
	var fwd: Vector2 = Vector2(sin(h), -cos(h))
	var right: Vector2 = Vector2(cos(h), sin(h))
	return Vector2(leader.flight.position.x, leader.flight.position.z) + right * offset.x - fwd * offset.y


func _on_wingman_died(_killer: Node, wingman: Aircraft) -> void:
	wingman_lost.emit(wingman)
