# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Spawn spike probe (M3-04 acceptance: spawning 30 ground units causes no frame spike > 4 ms).
##
## A Spawner prewarmed for one group of 30 Red AA guns (load time), a Blue aircraft circling over
## the site, the projectile pool and the full CombatFx. The simulation is stepped manually at 60 Hz:
## WARMUP_FRAMES idle frames, then the group is requested (all 30 at once, interval 0) and
## SAMPLE_FRAMES more frames run while the guns engage. Each frame is timed (spawner, units, pools,
## FX); the spike is the slowest frame from the spawn frame on. For comparison the same spawn is
## repeated with an empty pool (instantiation in play), which is what the pool avoids; that number
## is reported but not budgeted.
## Run: godot --headless --path . res://tools/probe_spawner.tscn
## Env: PROBE_BUDGET_MS (fail threshold, default 4.0), PROBE_SEED (default 2026), PROBE_UNITS (30).
## Prints one JSON line; exit 1 if the spike exceeds the budget, a pooled spawn created a node or a
## pool miss occurred.
extends Node

const AIRCRAFT: String = "res://src/flight/aircraft.tscn"
const AA_DEF: String = "res://content/units/red_aa_gun.tres"
const BANDS: String = "res://content/flight/altitude_bands.tres"
const SITE: Vector3 = Vector3(0, 0, -400)
const WARMUP_FRAMES: int = 60
const SAMPLE_FRAMES: int = 240
const DT: float = 1.0 / 60.0

var _nodes_created: int = 0


func _ready() -> void:
	var seed_value: int = OS.get_environment("PROBE_SEED").to_int() if OS.has_environment("PROBE_SEED") else 2026
	var budget: float = 4.0
	if OS.has_environment("PROBE_BUDGET_MS"):
		budget = OS.get_environment("PROBE_BUDGET_MS").to_float()
	var units: int = OS.get_environment("PROBE_UNITS").to_int() if OS.has_environment("PROBE_UNITS") else 30
	Rng.seed_mission(seed_value)
	AudioDirector.reset()
	var pooled: Dictionary = _run(units, true)
	var unpooled: Dictionary = _run(units, false)
	var spike: float = pooled["spike_ms"]
	var ok: bool = spike <= budget and pooled["nodes_created"] == 0 and pooled["pool_misses"] == 0
	var report: Dictionary = {
		"units": units,
		"spike_ms": spike,
		"spawn_call_ms": pooled["spawn_call_ms"],
		"baseline_p95_ms": pooled["baseline_p95_ms"],
		"after_p95_ms": pooled["after_p95_ms"],
		"nodes_created": pooled["nodes_created"],
		"pool_misses": pooled["pool_misses"],
		"prewarm_ms": pooled["prewarm_ms"],
		"unpooled_spike_ms": unpooled["spike_ms"],
		"unpooled_spawn_call_ms": unpooled["spawn_call_ms"],
		"aa_rounds_fired": pooled["rounds"],
		"budget_ms": budget,
		"cpu": OS.get_processor_name(),
		"godot": Engine.get_version_info().string,
	}
	print(JSON.stringify(report))
	get_tree().quit(0 if ok else 1)


## One scenario in its own subtree; `prewarm` false = every unit is instantiated at spawn time.
func _run(units: int, prewarm: bool) -> Dictionary:
	var root: Node3D = Node3D.new()
	add_child(root)
	var bands: AltitudeBandsDef = load(BANDS)
	var pool: ProjectilePool = ProjectilePool.new()
	pool.capacity = 1024
	pool.band_heights = bands
	root.add_child(pool)
	pool.set_physics_process(false)
	var missiles: MissilePool = MissilePool.new()
	missiles.capacity = 16
	missiles.band_heights = bands
	root.add_child(missiles)
	missiles.set_physics_process(false)
	var fx: CombatFx = CombatFx.new()
	fx.band_heights = bands
	fx.follow_settings = false
	root.add_child(fx)
	fx.set_process(false)
	fx.bind_pools(pool, missiles)
	var site: SpawnMarker3D = SpawnMarker3D.new()
	site.marker_id = &"probe_site"
	site.spread_radius = 250.0
	site.position = SITE
	root.add_child(site)
	var blue: Aircraft = (load(AIRCRAFT) as PackedScene).instantiate()
	root.add_child(blue)
	blue.set_physics_process(false)
	blue.place(Vector2(SITE.x, SITE.z + 300.0), 90.0)
	blue.projectile_pool = pool
	blue.missile_pool = missiles
	blue.input_source = _circle_input()
	pool.register_target(blue.combat_target)
	fx.watch_aircraft(blue)
	var spawner: Spawner = Spawner.new()
	spawner.unit_parent = root
	spawner.projectile_pool = pool
	spawner.missile_pool = missiles
	spawner.combat_fx = fx
	spawner.difficulty = Difficulty.Level.ACE
	root.add_child(spawner)
	spawner.set_physics_process(false)
	spawner.setup_markers(root)
	var group: SpawnGroupDef = SpawnGroupDef.new()
	group.id = &"probe_aa"
	group.unit = load(AA_DEF)
	group.count = units
	group.spawn_marker = &"probe_site"
	group.team = Team.Faction.RED
	var t_prewarm: int = Time.get_ticks_usec()
	if prewarm:
		spawner.prewarm([group])
	var prewarm_ms: float = (Time.get_ticks_usec() - t_prewarm) / 1000.0
	var created_before: int = _nodes_created
	var counter: Callable = func(_n: Node) -> void: _nodes_created += 1
	get_tree().node_added.connect(counter)
	var baseline: PackedFloat64Array = PackedFloat64Array()
	var after: PackedFloat64Array = PackedFloat64Array()
	var spike: float = 0.0
	var spawn_call_ms: float = 0.0
	for frame: int in WARMUP_FRAMES + SAMPLE_FRAMES:
		var t0: int = Time.get_ticks_usec()
		if frame == WARMUP_FRAMES:
			spawner.request(group)
			spawn_call_ms = (Time.get_ticks_usec() - t0) / 1000.0
		spawner.advance(DT)
		blue._physics_process(DT)
		for node: Node3D in spawner.active_units():
			(node as AaGun)._physics_process(DT)
		pool._physics_process(DT)
		missiles._physics_process(DT)
		fx.advance(DT)
		var ms: float = (Time.get_ticks_usec() - t0) / 1000.0
		if frame < WARMUP_FRAMES:
			baseline.append(ms)
		else:
			after.append(ms)
			spike = maxf(spike, ms)
	get_tree().node_added.disconnect(counter)
	var rounds: int = 0
	for node: Node3D in spawner.active_units():
		rounds += (node as AaGun).gun.rounds_fired_total
	var result: Dictionary = {
		"spike_ms": snappedf(spike, 0.001),
		"spawn_call_ms": snappedf(spawn_call_ms, 0.001),
		"baseline_p95_ms": snappedf(_percentile(baseline, 0.95), 0.001),
		"after_p95_ms": snappedf(_percentile(after, 0.95), 0.001),
		"nodes_created": _nodes_created - created_before,
		"pool_misses": spawner.pool_misses,
		"prewarm_ms": snappedf(prewarm_ms, 0.1),
		"rounds": rounds,
	}
	root.free()
	return result


## Blue aircraft circling the site (steady right turn) so the guns acquire and fire.
static func _circle_input() -> ReplayInputSource:
	var intents: Array[ControlIntent] = []
	for i: int in WARMUP_FRAMES + SAMPLE_FRAMES + 1:
		var c: ControlIntent = ControlIntent.new()
		c.steer = Vector2(0.35, 0.0)
		intents.append(c)
	return ReplayInputSource.new(intents)


static func _percentile(values: PackedFloat64Array, q: float) -> float:
	if values.is_empty():
		return 0.0
	var sorted: PackedFloat64Array = values.duplicate()
	sorted.sort()
	return sorted[clampi(ceili(q * sorted.size()) - 1, 0, sorted.size() - 1)]
