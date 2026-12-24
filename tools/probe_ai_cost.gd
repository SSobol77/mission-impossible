# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Measures the CPU cost of AI fighters (M2-06 budget: 12 AI fighters <= 2 ms per physics frame on
## the Linux reference machine). Spawns 6 Red and 6 Blue AI fighters (Pilot preset) that fight
## each other, steps the simulation manually for SAMPLE_SECONDS and times every aircraft step
## (AI decision + flight + weapons) separately from the projectile/missile pools.
## Run: godot --headless --path . res://tools/probe_ai_cost.tscn
## Env: PROBE_BUDGET_MS (fail threshold for the AI mean, default 2.0), PROBE_SEED (default 2026).
## Prints one JSON line; exit 1 if the mean AI cost per frame exceeds the threshold.
extends Node

const AIRCRAFT: String = "res://src/flight/aircraft.tscn"
const BLUE: String = "res://content/aircraft/blue_fighter_t1.tres"
const RED: String = "res://content/aircraft/red_fighter_t1.tres"
const PROFILE: String = "res://content/ai/fighter_pilot.tres"
const PER_SIDE: int = 6
const WARMUP_SECONDS: float = 2.0
const SAMPLE_SECONDS: float = 30.0
const DT: float = 1.0 / 60.0

var _units: Array[Aircraft] = []
var _pool: ProjectilePool
var _missiles: MissilePool


func _ready() -> void:
	var seed_value: int = OS.get_environment("PROBE_SEED").to_int() if OS.has_environment("PROBE_SEED") else 2026
	var budget: float = 2.0
	if OS.has_environment("PROBE_BUDGET_MS"):
		budget = OS.get_environment("PROBE_BUDGET_MS").to_float()
	Rng.seed_mission(seed_value)
	_pool = ProjectilePool.new()
	_pool.capacity = 1024
	add_child(_pool)
	_pool.set_physics_process(false)
	_missiles = MissilePool.new()
	_missiles.capacity = 64
	add_child(_missiles)
	_missiles.set_physics_process(false)
	var profile: AiProfileDef = load(PROFILE)
	for i: int in PER_SIDE:
		_spawn(BLUE, Vector2(-600.0 + i * 60.0, 600.0), 0.0, profile, i)
		_spawn(RED, Vector2(-600.0 + i * 60.0, -600.0), 180.0, profile, PER_SIDE + i)
	var ai_ms: PackedFloat64Array = PackedFloat64Array()
	var pool_ms: PackedFloat64Array = PackedFloat64Array()
	var warmup: int = roundi(WARMUP_SECONDS / DT)
	var frames: int = roundi(SAMPLE_SECONDS / DT)
	for frame: int in warmup + frames:
		var t0: int = Time.get_ticks_usec()
		for unit: Aircraft in _units:
			unit._physics_process(DT)
		var t1: int = Time.get_ticks_usec()
		_pool.step(DT)
		_missiles.step(DT)
		var t2: int = Time.get_ticks_usec()
		if frame >= warmup:
			ai_ms.append((t1 - t0) / 1000.0)
			pool_ms.append((t2 - t1) / 1000.0)
	var alive: int = 0
	var rounds: int = 0
	var damaged: int = 0
	for unit: Aircraft in _units:
		if not unit.health.is_dead():
			alive += 1
		if unit.health.hp < unit.health.max_hp:
			damaged += 1
		if unit.primary_gun != null:
			rounds += unit.primary_gun.rounds_fired_total
	var report: Dictionary = {
		"ai_fighters": _units.size(),
		"frames": frames,
		"ai_mean_ms": snappedf(_mean(ai_ms), 0.001),
		"ai_p95_ms": snappedf(_percentile(ai_ms, 0.95), 0.001),
		"ai_max_ms": snappedf(_percentile(ai_ms, 1.0), 0.001),
		"pools_mean_ms": snappedf(_mean(pool_ms), 0.001),
		"budget_ms": budget,
		"alive_after": alive,
		"damaged": damaged,
		"rounds_fired": rounds,
		"cpu": OS.get_processor_name(),
		"godot": Engine.get_version_info().string,
	}
	print(JSON.stringify(report))
	get_tree().quit(1 if _mean(ai_ms) > budget else 0)


func _spawn(def_path: String, pos: Vector2, heading: float, profile: AiProfileDef, index: int) -> void:
	var aircraft: Aircraft = (load(AIRCRAFT) as PackedScene).instantiate()
	aircraft.definition = load(def_path)
	add_child(aircraft)
	aircraft.set_physics_process(false)
	aircraft.place(pos, heading)
	aircraft.projectile_pool = _pool
	aircraft.missile_pool = _missiles
	_pool.register_target(aircraft.combat_target)
	var ai: AiInputSource = AiInputSource.new(aircraft, profile, Rng.stream(StringName("ai_%d" % index)))
	# Both flights patrol the centre of the arena, so they meet and fight.
	ai.set_patrol_area(Vector2.ZERO)
	aircraft.input_source = ai
	_units.append(aircraft)


static func _mean(values: PackedFloat64Array) -> float:
	var total: float = 0.0
	for v: float in values:
		total += v
	return total / maxf(values.size(), 1.0)


static func _percentile(values: PackedFloat64Array, q: float) -> float:
	var sorted: PackedFloat64Array = values.duplicate()
	sorted.sort()
	return sorted[clampi(ceili(q * sorted.size()) - 1, 0, sorted.size() - 1)]
