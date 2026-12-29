# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## AI duels (M8-61, docs/16-balance-qualification.md): two aircraft with the same pilot profile fight in empty air until
## one is destroyed or MAX_S have passed. Every second fight swaps the sides. No reserve lives, clouds or terrain: this
## compares aircraft, not players.
## Run: PROBE_AIRCRAFT=blue_fighter_t1:red_fighter_t1 godot --headless --path . res://tools/probe_ai_duel.tscn
## Env: PROBE_AIRCRAFT (two AircraftDef ids; "@300" behind one = its upgrade levels of engine, armour and weapons),
## PROBE_SEED (first of the seeds, multiplied by 1000), PROBE_FIGHTS (default 100). Prints one JSON line.
extends Node

enum Outcome { FIRST = 0, SECOND = 1, DRAW = 2 }

const DT: float = 1.0 / 60.0
const MAX_S: float = 120.0
const START_M: float = 700.0
const LATERAL_M: float = 400.0
const PROFILE: String = "res://content/ai/scripted_pilot.tres"
const BANDS: String = "res://content/flight/altitude_bands.tres"

var _first: AircraftDef
var _second: AircraftDef


func _ready() -> void:
	var names: PackedStringArray = OS.get_environment("PROBE_AIRCRAFT").split(":")
	if names.size() != 2:
		push_error("PROBE_AIRCRAFT needs two aircraft, a:b")
		get_tree().quit(2)
		return
	_first = _definition(names[0], Team.Faction.BLUE)
	_second = _definition(names[1], Team.Faction.RED)
	var fights: int = OS.get_environment("PROBE_FIGHTS").to_int() if OS.has_environment("PROBE_FIGHTS") else 100
	var base: int = OS.get_environment("PROBE_SEED").to_int() * 1000
	var count: Array[int] = [0, 0, 0]
	var time_s: float = 0.0
	for i: int in fights:
		var fight: Vector2 = _fight(base + i, i % 2 == 1)
		count[roundi(fight.x)] += 1
		time_s += fight.y
	var report: Dictionary = {
		"duel": OS.get_environment("PROBE_AIRCRAFT"),
		"a_wins": count[Outcome.FIRST],
		"b_wins": count[Outcome.SECOND],
		"draws": count[Outcome.DRAW],
		"mean_s": snappedf(time_s / maxf(fights, 1.0), 0.1),
	}
	print(JSON.stringify(report))
	get_tree().quit(0)


func _definition(text: String, team: Team.Faction) -> AircraftDef:
	var parts: PackedStringArray = text.split("@")
	var def: AircraftDef = load("res://content/aircraft/%s.tres" % parts[0]) as AircraftDef
	def = ProbeSetup.upgraded(def, parts[1] if parts.size() > 1 else "").duplicate() as AircraftDef
	def.team = team
	return def


## x = Outcome, y = seconds.
func _fight(seed_value: int, swapped: bool) -> Vector2:
	Rng.seed_mission(seed_value)
	var root: Node3D = Node3D.new()
	add_child(root)
	var pool: ProjectilePool = ProjectilePool.new()
	pool.capacity = 1024
	root.add_child(pool)
	pool.set_physics_process(false)
	pool.band_heights = load(BANDS)
	var missiles: MissilePool = MissilePool.new()
	missiles.capacity = 32
	missiles.band_heights = pool.band_heights
	root.add_child(missiles)
	missiles.set_physics_process(false)
	var lateral: float = Rng.stream(&"duel_place").randf_range(-LATERAL_M, LATERAL_M)
	var profile: AiProfileDef = (load(PROFILE) as AiProfileDef).duplicate() as AiProfileDef
	profile.break_off_hp_ratio = 0.0
	profile.patrol_radius = 120.0
	var south: Aircraft = _spawn(root, pool, missiles, _second if swapped else _first)
	south.place(Vector2(lateral, START_M), 0.0)
	var north: Aircraft = _spawn(root, pool, missiles, _first if swapped else _second)
	north.place(Vector2(-lateral, -START_M), 180.0)
	for i: int in 2:
		var aircraft: Aircraft = [south, north][i]
		var ai: AiInputSource = AiInputSource.new(aircraft, profile, Rng.stream(StringName("duel_%d" % i)))
		ai.set_patrol_area(Vector2.ZERO)
		aircraft.input_source = ai
	var outcome: Outcome = Outcome.DRAW
	var time_s: float = 0.0
	while time_s < MAX_S:
		time_s += DT
		south._physics_process(DT)
		north._physics_process(DT)
		pool.step(DT)
		missiles.step(DT)
		var south_dead: bool = south.health.is_dead()
		var north_dead: bool = north.health.is_dead()
		if south_dead or north_dead:
			if south_dead != north_dead:
				outcome = Outcome.FIRST if north_dead != swapped else Outcome.SECOND
			break
	remove_child(root)
	root.free()
	return Vector2(outcome, time_s)


func _spawn(root: Node3D, pool: ProjectilePool, missiles: MissilePool, def: AircraftDef) -> Aircraft:
	var aircraft: Aircraft = (load("res://src/flight/aircraft.tscn") as PackedScene).instantiate()
	aircraft.definition = def
	root.add_child(aircraft)
	aircraft.set_physics_process(false)
	aircraft.projectile_pool = pool
	aircraft.missile_pool = missiles
	pool.register_target(aircraft.combat_target)
	return aircraft
