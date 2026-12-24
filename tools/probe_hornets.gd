# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Measures the CPU cost of a Hornet swarm (M4-11 budget: 6 Hornets <= 0.5 ms per physics frame on
## the Linux reference machine). Six Red Hornets with their pursuit pilot chase a Blue aircraft that
## circles the arena in HIGH (out of their reach, so the swarm lives through the whole sample) among
## 40 more registered targets (Blue ground units and Red aircraft) that every scan has to skip.
## Times the six drone steps (pilot + flight + DroneBrain) per frame.
## Run: godot --headless --path . res://tools/probe_hornets.tscn
## Env: PROBE_BUDGET_MS (fail threshold for the mean, default 0.5), PROBE_SEED (default 2026).
## Prints one JSON line; exit 1 if the mean cost per frame exceeds the threshold or a hornet died.
extends Node

const AIRCRAFT: String = "res://src/flight/aircraft.tscn"
const HORNET: String = "res://content/units/drones/red_hornet.tres"
const SWARM: int = 6
const CLUTTER: int = 40
const WARMUP_SECONDS: float = 2.0
const SAMPLE_SECONDS: float = 30.0
const DT: float = 1.0 / 60.0
const ORBIT_RADIUS_M: float = 700.0
const ORBIT_SPEED: float = 110.0

var _hornets: Array[Aircraft] = []
var _pool: ProjectilePool
var _healths: Array[Health] = []


func _ready() -> void:
	var seed_value: int = OS.get_environment("PROBE_SEED").to_int() if OS.has_environment("PROBE_SEED") else 2026
	var budget: float = 0.5
	if OS.has_environment("PROBE_BUDGET_MS"):
		budget = OS.get_environment("PROBE_BUDGET_MS").to_float()
	Rng.seed_mission(seed_value)
	_pool = ProjectilePool.new()
	_pool.capacity = 64
	add_child(_pool)
	_pool.set_physics_process(false)
	var prey: CombatTarget = _target(Team.Faction.BLUE, Vector2(ORBIT_RADIUS_M, 0.0), AltitudeBand.Band.HIGH, false)
	var rng: RandomNumberGenerator = Rng.stream(&"probe_hornets")
	for i: int in CLUTTER:
		var pos: Vector2 = Vector2(rng.randf_range(-3000.0, 3000.0), rng.randf_range(-3000.0, 3000.0))
		var team: Team.Faction = Team.Faction.BLUE if i % 2 == 0 else Team.Faction.RED
		# Blue clutter is ground (far outside the dive radius), Red clutter is friendly air.
		if team == Team.Faction.BLUE:
			pos = pos.normalized() * maxf(pos.length(), 2500.0)
		_target(team, pos, AltitudeBand.Band.LOW, team == Team.Faction.BLUE)
	for i: int in SWARM:
		_spawn(Vector2(-200.0 + i * 40.0, 900.0), 0.0)
	var drone_ms: PackedFloat64Array = PackedFloat64Array()
	var warmup: int = roundi(WARMUP_SECONDS / DT)
	var frames: int = roundi(SAMPLE_SECONDS / DT)
	var angle: float = 0.0
	for frame: int in warmup + frames:
		angle += ORBIT_SPEED / ORBIT_RADIUS_M * DT
		var at: Vector2 = Vector2.from_angle(angle) * ORBIT_RADIUS_M
		prey.update(at, AltitudeBand.Band.HIGH, Vector2.from_angle(angle + PI * 0.5) * ORBIT_SPEED)
		var t0: int = Time.get_ticks_usec()
		for unit: Aircraft in _hornets:
			unit._physics_process(DT)
		var t1: int = Time.get_ticks_usec()
		if frame >= warmup:
			drone_ms.append((t1 - t0) / 1000.0)
	var alive: int = 0
	var closest: float = INF
	for unit: Aircraft in _hornets:
		if not unit.is_destroyed():
			alive += 1
		closest = minf(closest, unit.combat_target.ground_pos.distance_to(prey.ground_pos))
	var report: Dictionary = {
		"hornets": _hornets.size(),
		"targets": _pool.target_count(),
		"frames": frames,
		"mean_ms": snappedf(_mean(drone_ms), 0.001),
		"p95_ms": snappedf(_percentile(drone_ms, 0.95), 0.001),
		"max_ms": snappedf(_percentile(drone_ms, 1.0), 0.001),
		"budget_ms": budget,
		"alive_after": alive,
		"closest_m": snappedf(closest, 0.1),
		"cpu": OS.get_processor_name(),
		"godot": Engine.get_version_info().string,
	}
	print(JSON.stringify(report))
	for health: Health in _healths:
		health.free()
	get_tree().quit(1 if _mean(drone_ms) > budget or alive < SWARM else 0)


func _spawn(pos: Vector2, heading: float) -> void:
	var aircraft: Aircraft = (load(AIRCRAFT) as PackedScene).instantiate()
	aircraft.definition = load(HORNET)
	add_child(aircraft)
	aircraft.set_physics_process(false)
	aircraft.place(pos, heading)
	aircraft.projectile_pool = _pool
	_pool.band_heights = aircraft.band_heights
	_pool.register_target(aircraft.combat_target)
	aircraft.input_source = DroneInputSource.new(aircraft, Vector2.ZERO)
	_hornets.append(aircraft)


func _target(team: Team.Faction, pos: Vector2, band: AltitudeBand.Band, ground: bool) -> CombatTarget:
	var health: Health = Health.new()
	health.configure(1000.0, 0.0, team)
	_healths.append(health)
	var target: CombatTarget = CombatTarget.new(health, 6.0, band, pos)
	target.is_ground = ground
	_pool.register_target(target)
	return target


static func _mean(values: PackedFloat64Array) -> float:
	var total: float = 0.0
	for v: float in values:
		total += v
	return total / maxf(values.size(), 1.0)


static func _percentile(values: PackedFloat64Array, q: float) -> float:
	var sorted: PackedFloat64Array = values.duplicate()
	sorted.sort()
	return sorted[clampi(ceili(q * sorted.size()) - 1, 0, sorted.size() - 1)]
