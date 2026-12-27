# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Role probe (M4-09): flies a CAS mission once per allowed aircraft with the scripted ground-attack
## pilot (StrikeInputSource): guns for scouts and fighters (the scout also taps Mark), bombs for
## bombers. Targets: living Red ground sites (AA, SAM, radar; nearest first) and Red ground battle
## units within `GROUND_RADIUS_M` of the mission's HoldPoint capture point (guns: vehicles they hurt
## before heavy tanks, `StrikeInputSource.guns_hurt`; bombs: tanks before trucks; nearest to the point first). Guns
## attack the sites first,
## bombers the battle units first (a bomber does not survive a head-on run at flak). Enemy units keep the
## mission's difficulty (Pilot unless the mission says otherwise). Shows that the mission is
## completable with each role without player skill. Guns keep the default control settings (aim assist
## and auto fire on, as for a new player). While a hostile aircraft is within
## `THREAT_RANGE_M`, the standard AI fighter pilot (Pilot profile) flies instead, as a player turns to
## fight attacking fighters (the bomber keeps bombing). Wingmen are ordered to engage ground targets,
## and to cover the player while hostile aircraft are near. After each pass the pilot turns towards the
## player spawn (own rear) before the next run.
## Escort missions (EscortUnitDef): the pilot loiters over the first living escorted unit and the
## threat range also counts around every escorted unit.
## Interception (M8-37): when the primary objective is to shoot down raid aircraft, or to bring escorted units
## through, scouts and fighters fly InterceptInputSource: raid aircraft nearest to the defended area first, or the
## hostile aircraft nearest to an escorted unit. The wingmen then get "attack my target" once it is ahead.
## Run: godot --headless --fixed-fps 60 --path . res://tools/probe_mission_roles.tscn
## Env: PROBE_GUN_TARGETS=trucks|nearest (guns take trucks first, the choice before M8-59, or simply the nearest unit;
## default: units that a round really hurts come first), PROBE_MISSION (default
## res://content/missions/m03/mission.tres), PROBE_ROLES (comma list of
## scout, fighter, bomber; default all allowed), PROBE_AIRCRAFT (comma list of AircraftDef ids, e.g.
## blue_bomber_t2; default all allowed), PROBE_TIMEOUT_S (default: the mission's time limit
## + 5 s), PROBE_TRACE=1 (one state line every 2 s), PROBE_NO_WEAPONS=1 (control run: same passes
## without firing, auto fire, releasing or wingman orders; the mission is expected to fail),
## PROBE_PROFILE=fighter_ace (air combat skill of the scripted pilot, default the Pilot profile),
## PROBE_SEED (replaces the mission seed, to tell a balance change from one unlucky fight),
## PROBE_JITTER, PROBE_HANDICAP and PROBE_UPGRADES (see ProbeSetup),
## PROBE_PRIMARY=first|last (sites of the primary DestroyTargets groups, extra groups and target
## markers are attacked before / only after every other site; "last"
## is a player going for all stars, since the mission ends when the primary objective completes). Prints one JSON
## line per role; exit 0 only when every role succeeded.
extends Node

const SCENE: String = "res://src/mission/mission_sandbox.tscn"
const DEFAULT_MISSION: String = "res://content/missions/m03/mission.tres"
const GROUND_RADIUS_M: float = 1500.0
const THREAT_RANGE_M: float = 1200.0
## Bombers descend from the HIGH transit band to the MID bomb band this far from the target.
const BOMBER_RUN_IN_M: float = 450.0
## Hostile aircraft this close to an escorted unit are attacked first.
const ESCORT_GUARD_M: float = 2500.0
## A hostile fighter this close to the pilot is fought before anything else.
const SELF_DEFENCE_M: float = 700.0
const DEFENDER_PROFILE: String = "res://content/ai/scripted_pilot.tres"
const ROLE_NAMES: Dictionary[int, String] = {
	AircraftDef.Role.SCOUT: "scout", AircraftDef.Role.FIGHTER: "fighter", AircraftDef.Role.BOMBER: "bomber"
}

var _mission_path: String = DEFAULT_MISSION
## Keeps the cached mission (and its PROBE_SEED) alive between the runs.
var _mission: MissionDef
var _queue: Array[AircraftDef] = []
var _timeout_s: float = 0.0
var _sandbox: FlightSandbox
var _controller: MissionController
var _pilot: StrikeInputSource
var _aircraft: AircraftDef
var _elapsed: float = 0.0
var _result: MissionResult
var _hold_point: Vector2 = Vector2.ZERO
var _hold_marker: StringName = &""
var _failures: int = 0
## Last command given to the wingmen (-1 = none yet).
var _wing_command: int = -1
## Target of the last "attack my target" order (null = none).
var _wing_target: CombatTarget
var _trace: bool = OS.get_environment("PROBE_TRACE") == "1"
var _no_weapons: bool = OS.get_environment("PROBE_NO_WEAPONS") == "1"
## "" = units that the guns hurt first, "trucks" = trucks before everything else, "nearest" = no preference.
var _gun_targets: String = OS.get_environment("PROBE_GUN_TARGETS")
## "first", "last" or "" (primary sites sorted with the others by distance).
var _primary_order: String = OS.get_environment("PROBE_PRIMARY")
## Spawn groups named by primary DestroyTargets objectives.
var _primary_groups: Array[StringName] = []
## Group of the mission's EscortUnit objective (empty without one): the pilot loiters over it and
## turns to fight hostile aircraft near it, as an escort does.
var _escort_group: StringName = &""
## Area that raid aircraft must not reach (interception missions, else empty).
var _raid_marker: StringName = &""


func _ready() -> void:
	if OS.has_environment("PROBE_MISSION"):
		_mission_path = OS.get_environment("PROBE_MISSION")
	var mission: MissionDef = load(_mission_path) as MissionDef
	_mission = mission
	if OS.get_environment("PROBE_SEED") != "":
		mission.mission_seed = OS.get_environment("PROBE_SEED").to_int()
	var wanted: PackedStringArray = PackedStringArray()
	if OS.has_environment("PROBE_ROLES"):
		wanted = OS.get_environment("PROBE_ROLES").split(",", false)
	var ids: PackedStringArray = PackedStringArray()
	if OS.has_environment("PROBE_AIRCRAFT"):
		ids = OS.get_environment("PROBE_AIRCRAFT").split(",", false)
	# Named aircraft may be any of the player's roster (M8-30), else the mission's recommended ones.
	var candidates: Array[AircraftDef] = mission.allowed_aircraft
	if not ids.is_empty():
		candidates = AircraftUnlocks.roster().aircraft
	for def: AircraftDef in candidates:
		if not wanted.is_empty() and not wanted.has(ROLE_NAMES[def.role]):
			continue
		if not ids.is_empty() and not ids.has(String(def.id)):
			continue
		_queue.append(def)
	_timeout_s = mission.time_limit_s + 5.0 if mission.time_limit_s > 0.0 else 600.0
	if OS.has_environment("PROBE_TIMEOUT_S"):
		_timeout_s = OS.get_environment("PROBE_TIMEOUT_S").to_float()
	for objective: ObjectiveDef in mission.objectives:
		if objective is HoldPointDef:
			_hold_marker = (objective as HoldPointDef).capture_marker
		if objective is EscortUnitDef:
			_escort_group = (objective as EscortUnitDef).escort_group
		var destroy: DestroyTargetsDef = objective as DestroyTargetsDef
		if destroy != null and destroy.role == ObjectiveDef.Role.PRIMARY and _is_raid(mission, destroy):
			_raid_marker = destroy.fail_area_marker
			_hold_marker = _raid_marker
		# Stage targets (M7-05 finale) lead to the primary, so they count as primary sites too.
		if destroy != null and destroy.role in [ObjectiveDef.Role.PRIMARY, ObjectiveDef.Role.STAGE]:
			_primary_groups.append_array(destroy.target_groups())
			# Map-placed targets (M7-03 bridge spans): the groups spawned on the target markers.
			for group: SpawnGroupDef in mission.spawn_groups:
				if destroy.target_markers.has(group.spawn_marker):
					_primary_groups.append(group.id)
	_start_next()


## True when the targets of `destroy` are aircraft that must not reach an area (convoys have the same rule).
func _is_raid(mission: MissionDef, destroy: DestroyTargetsDef) -> bool:
	if destroy.fail_area_marker == &"":
		return false
	for group: SpawnGroupDef in mission.spawn_groups:
		if group.id == destroy.target_group:
			return group.unit is AircraftDef
	return false


func _start_next() -> void:
	if _queue.is_empty():
		get_tree().quit(1 if _failures > 0 else 0)
		return
	_aircraft = _queue.pop_front()
	_elapsed = 0.0
	_result = null
	_wing_command = -1
	_wing_target = null
	SceneRouter.current_params = {
		MissionController.PARAMS_KEY: _mission_path, MissionController.AIRCRAFT_KEY: _aircraft
	}
	_sandbox = (load(SCENE) as PackedScene).instantiate()
	_sandbox.use_device_input = false
	var results: Node = _sandbox.get_node(^"ResultsScreen")
	_sandbox.remove_child(results)
	results.free()
	ProbeSetup.attach(_sandbox)
	add_child(_sandbox)
	_controller = _sandbox.get_node(^"MissionController")
	ProbeSetup.jitter(_sandbox.aircraft, _mission.mission_seed)
	_controller.mission_finished.connect(func(r: MissionResult) -> void: _result = r)
	var marker: Node3D = _controller.spawner.marker(_hold_marker) as Node3D if _hold_marker != &"" else null
	_hold_point = Vector2(marker.global_position.x, marker.global_position.z) if marker != null else Vector2.ZERO
	var bombs: bool = _aircraft.role == AircraftDef.Role.BOMBER
	var attack: StrikeInputSource.Attack = StrikeInputSource.Attack.BOMBS if bombs else StrikeInputSource.Attack.GUNS
	_pilot = StrikeInputSource.new(_sandbox.aircraft, attack, _targets)
	_pilot.loiter_point = _hold_point
	var spawn: Node3D = _controller.spawner.marker(MissionController.PLAYER_SPAWN_MARKER) as Node3D
	if spawn != null:
		_pilot.egress_point = Vector2(spawn.global_position.x, spawn.global_position.z)
	_pilot.mark = _aircraft.role == AircraftDef.Role.SCOUT
	if bombs:
		# Bombers cross flak cover in the HIGH band (out of flak reach) and descend only for the run.
		_pilot.transit_band = AltitudeBand.Band.HIGH
		_pilot.run_in_m = BOMBER_RUN_IN_M
	var gun: WeaponDef = _gun()
	if gun != null:
		_pilot.gun_range_m = gun.range_m * 0.9
		_pilot.projectile_speed = gun.projectile_speed
	if not bombs:
		# A bomber keeps bombing under attack (turret, flares and wingmen defend it); others turn to fight.
		# A player with a damaged aircraft and no wingmen fights on; the AI profile would keep away for good.
		var profile: AiProfileDef = (load(_defender_profile()) as AiProfileDef).duplicate() as AiProfileDef
		profile.break_off_hp_ratio = 0.0
		if _raid_marker != &"" or _escort_group != &"":
			var defender: InterceptInputSource = InterceptInputSource.new(
				_sandbox.aircraft, profile, Rng.stream(&"probe_defender")
			)
			defender.priority_provider = _air_priorities
			defender.hold_fire = _no_weapons
			defender.set_patrol_area(_hold_point)
			_pilot.defender = defender
		else:
			_pilot.defender = AiInputSource.new(_sandbox.aircraft, profile, Rng.stream(&"probe_defender"))
		_pilot.threat_check = _air_threat
		_pilot.defender_patrols = _escort_group != &""
	if _no_weapons:
		_pilot.gun_range_m = 0.0
		_pilot.release_radius_m = -1.0
		if _sandbox.aircraft.primary_gun != null:
			_sandbox.aircraft.primary_gun.auto_fire_enabled = false
	_sandbox.set_input_source(_pilot)


## Wingmen orders a player gives with the HUD radial: engage ground targets, cover when fighters come.
func _command_wingmen() -> void:
	if _controller.wingmen == null or _no_weapons:
		return
	var wanted: AiInputSource.Command = AiInputSource.Command.ENGAGE_GROUND
	if _air_threat():
		wanted = AiInputSource.Command.COVER
		var ai: AiInputSource = _pilot.defender as AiInputSource
		if ai != null and ai.target != null and _air_priorities().has(ai.target):
			if ai.target == _wing_target:
				return
			if _controller.wingmen.player_target() == ai.target:
				_wing_target = ai.target
				_wing_command = _controller.wingmen.command_all(AiInputSource.Command.ATTACK_TARGET)
				return
	_wing_target = null
	if wanted != _wing_command:
		_wing_command = _controller.wingmen.command_all(wanted)


## The fighting skill of the scripted pilot: PROBE_PROFILE (e.g. fighter_ace) or the Pilot profile.
func _defender_profile() -> String:
	var id: String = OS.get_environment("PROBE_PROFILE")
	return DEFENDER_PROFILE if id == "" else "res://content/ai/%s.tres" % id


func _gun() -> WeaponDef:
	var path: String = Aircraft.WEAPON_PATH % _aircraft.primary_weapon_id
	if _aircraft.primary_weapon_id == &"" or not ResourceLoader.exists(path):
		return null
	return load(path) as WeaponDef


## Hostile aircraft that decide the mission, most urgent first: the raid aircraft of an interception mission
## (nearest to the defended area), or the ones around an escorted unit. Empty in other missions.
func _air_priorities() -> Array[CombatTarget]:
	var out: Array[CombatTarget] = []
	var close: Array[CombatTarget] = []
	var guarded: Array[Vector2] = _escort_positions()
	var intercept: bool = _raid_marker != &""
	if not intercept and guarded.is_empty():
		return out
	var from: Vector2 = _hold_point if intercept else guarded[0]
	var me: Vector2 = _sandbox.aircraft.combat_target.ground_pos
	for node: Node3D in _controller.spawner.active_units():
		var other: Aircraft = node as Aircraft
		if other == null or other.is_destroyed() or other.definition.team != Team.Faction.RED:
			continue
		if other.definition.role != AircraftDef.Role.BOMBER:
			if other.combat_target.ground_pos.distance_to(me) <= SELF_DEFENCE_M:
				close.append(other.combat_target)
				continue
		if intercept and not _primary_groups.has(_controller.spawner.group_of(other)):
			continue
		if not intercept and other.combat_target.ground_pos.distance_to(from) > ESCORT_GUARD_M:
			continue
		out.append(other.combat_target)
	_sort_by_distance(close, me)
	_sort_by_distance(out, from)
	close.append_array(out)
	return close


## True while a hostile aircraft is within `THREAT_RANGE_M` of the player or of an escorted unit, or while an
## aircraft that decides the mission is in the air (scouts and fighters fly to it).
func _air_threat() -> bool:
	if not _air_priorities().is_empty():
		return true
	var a: Aircraft = _sandbox.aircraft
	var guarded: Array[Vector2] = [Vector2(a.flight.position.x, a.flight.position.z)]
	guarded.append_array(_escort_positions())
	for node: Node3D in _controller.spawner.active_units():
		var other: Aircraft = node as Aircraft
		if other == null or other.is_destroyed() or other.definition.team == a.definition.team:
			continue
		for at: Vector2 in guarded:
			if other.combat_target.ground_pos.distance_to(at) <= THREAT_RANGE_M:
				return true
	return false


## Ground positions of the living units of the escort group.
func _escort_positions() -> Array[Vector2]:
	var out: Array[Vector2] = []
	if _escort_group == &"":
		return out
	for node: Node3D in _controller.spawner.active_units():
		var unit: Aircraft = node as Aircraft
		if unit != null and not unit.is_destroyed() and _controller.spawner.group_of(unit) == _escort_group:
			out.append(unit.combat_target.ground_pos)
	return out


## Targets in priority order (see the header).
func _targets() -> Array[CombatTarget]:
	var from: Vector2 = Vector2(_sandbox.aircraft.flight.position.x, _sandbox.aircraft.flight.position.z)
	var sites: Array[CombatTarget] = []
	var primary: Array[CombatTarget] = []
	for node: Node3D in _controller.spawner.active_units():
		var site: GroundSite = node as GroundSite
		if site == null or not site.combat_target.is_alive() or site.combat_target.team() != Team.Faction.RED:
			continue
		if _primary_order != "" and _primary_groups.has(_controller.spawner.group_of(site)):
			primary.append(site.combat_target)
		else:
			sites.append(site.combat_target)
	_sort_by_distance(sites, from)
	_sort_by_distance(primary, from)
	if _primary_order == "first":
		primary.append_array(sites)
		sites = primary
	else:
		sites.append_array(primary)
	var units: Array[CombatTarget] = _battle_targets()
	if _pilot.attack == StrikeInputSource.Attack.BOMBS:
		units.append_array(sites)
		return units
	sites.append_array(units)
	return sites


## Red ground battle units near the hold point: preferred kind first, nearest to the point first.
func _battle_targets() -> Array[CombatTarget]:
	var out: Array[CombatTarget] = []
	var battle: GroundBattle = _controller.ground_battle
	if battle == null:
		return out
	var first_kind: GroundUnitDef.Kind = GroundUnitDef.Kind.TRUCK
	if _pilot.attack == StrikeInputSource.Attack.BOMBS:
		first_kind = GroundUnitDef.Kind.TANK
	var preferred: Array[CombatTarget] = []
	for slot: int in battle.active_slots():
		var unit: CombatTarget = battle.slot_combat_target(slot)
		if battle.slot_team(slot) != Team.Faction.RED or not unit.is_alive():
			continue
		if unit.ground_pos.distance_to(_hold_point) > GROUND_RADIUS_M:
			continue
		var guns: bool = _pilot.attack == StrikeInputSource.Attack.GUNS
		var soft: bool = (
			guns
			and _gun_targets == ""
			and StrikeInputSource.guns_hurt(_gun(), _aircraft.power_scale, battle.slot_def(slot))
		)
		if soft or battle.slot_def(slot).kind == first_kind or (guns and _gun_targets == "nearest"):
			preferred.append(unit)
		else:
			out.append(unit)
	_sort_by_distance(preferred, _hold_point)
	_sort_by_distance(out, _hold_point)
	preferred.append_array(out)
	return preferred


static func _sort_by_distance(list: Array[CombatTarget], to: Vector2) -> void:
	list.sort_custom(
		func(a: CombatTarget, b: CombatTarget) -> bool:
			return a.ground_pos.distance_squared_to(to) < b.ground_pos.distance_squared_to(to)
	)


func _physics_process(delta: float) -> void:
	if _sandbox == null:
		return
	_elapsed += delta
	var escorts: Array[Vector2] = _escort_positions()
	if not escorts.is_empty():
		_pilot.loiter_point = escorts[0]
	_command_wingmen()
	if _trace and Engine.get_physics_frames() % 120 == 0:
		_print_trace()
	if _result == null and _elapsed < _timeout_s:
		return
	var ok: bool = _result != null and _result.succeeded()
	if not ok:
		_failures += 1
	var report: Dictionary = {
		"mission": String(_controller.mission.id),
		"role": ROLE_NAMES[_aircraft.role],
		"aircraft": String(_aircraft.id),
		"success": ok,
		"reason": MissionResult.Reason.keys()[_result.reason] if _result != null else "TIMEOUT",
		"mission_time_s": snappedf(_controller.director.time_s, 0.1),
		"stars": _result.stars if _result != null else 0,
		"player_max_hp": _sandbox.aircraft.health.max_hp,
		"player_hp": snappedf(_sandbox.aircraft.health.hp, 0.1),
		"player_losses": _controller.world.player_losses(),
		"kills": _result.kills if _result != null else 0,
		"passes": _pilot.passes,
		"releases": _pilot.releases,
		"flares": _pilot.flares_used,
		"fire_s": snappedf(_pilot.fire_ticks / float(Engine.physics_ticks_per_second), 0.1),
		"defend_s": snappedf(_pilot.defend_ticks / float(Engine.physics_ticks_per_second), 0.1),
		"front":
		snappedf(_controller.ground_battle.front_balance(), 0.01) if _controller.ground_battle != null else -1.0,
	}
	print(JSON.stringify(report))
	remove_child(_sandbox)
	_sandbox.queue_free()
	_sandbox = null
	_start_next.call_deferred()


func _print_trace() -> void:
	var a: Aircraft = _sandbox.aircraft
	var t: CombatTarget = _pilot.target
	var line: Dictionary = {
		"t": snappedf(_controller.director.time_s, 0.1),
		"pos": [roundi(a.flight.position.x), roundi(a.flight.position.z)],
		"band": a.flight.effective_band(),
		"hp": snappedf(a.health.hp, 0.1),
		"rounds": a.primary_gun.rounds_fired_total if a.primary_gun != null else 0,
		"fire_s": snappedf(_pilot.fire_ticks / float(Engine.physics_ticks_per_second), 0.1),
		"target": [roundi(t.ground_pos.x), roundi(t.ground_pos.y), roundi(t.health.hp)] if t != null else [],
		"front":
		snappedf(_controller.ground_battle.front_balance(), 0.01) if _controller.ground_battle != null else -1.0,
		"red": _controller.ground_battle.unit_count(Team.Faction.RED) if _controller.ground_battle != null else 0,
		"threat": _air_threat(),
		"red_units": _controller.spawner.team_alive(Team.Faction.RED),
		"blue": _controller.ground_battle.unit_count(Team.Faction.BLUE) if _controller.ground_battle != null else 0,
		"escorts": _escort_positions().size(),
	}
	print(JSON.stringify(line))
