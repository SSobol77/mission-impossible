# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Ground battle cost probe (M4-04 acceptance: 60 ground units <= 1.5 ms/frame on the Linux reference).
##
## The standard battle (content/ground/battle_standard.tres) on two lanes, run until both sides are at
## their cap (30 + 30 units) and kept there; aircraft weapons are wired through a ProjectilePool so
## every unit is a registered CombatTarget. Each 60 Hz physics frame is timed: battle step (20 Hz
## ticks land on every third frame) + view refresh (interpolation, culling, MultiMesh writes).
## Reported: mean and p99 frame cost and the cost of a tick frame; the budget applies to the mean
## of tick frames (the worst regular frame), so the throttled design cannot hide behind idle frames.
## Run: godot --headless --path . res://tools/probe_ground_battle.tscn
## Env: PROBE_BUDGET_MS (default 1.5), PROBE_SEED (default 2026), PROBE_SECONDS (sampled, default 60).
## Prints one JSON line; exit 1 when over budget or fewer than 60 units were alive while sampling.
extends Node

const BATTLE: String = "res://content/ground/battle_standard.tres"
const DT: float = 1.0 / 60.0
const LANES: Array[float] = [-300.0, 300.0]


func _ready() -> void:
	var seed_value: int = OS.get_environment("PROBE_SEED").to_int() if OS.has_environment("PROBE_SEED") else 2026
	var budget: float = (
		OS.get_environment("PROBE_BUDGET_MS").to_float() if OS.has_environment("PROBE_BUDGET_MS") else 1.5
	)
	var seconds: float = OS.get_environment("PROBE_SECONDS").to_float() if OS.has_environment("PROBE_SECONDS") else 60.0
	var def: GroundBattleDef = (load(BATTLE) as GroundBattleDef).duplicate()
	# Keep both sides at the cap: waves every 5 s refill losses.
	def.wave_interval_s = 5.0
	def.initial_waves = 8
	var pool: ProjectilePool = ProjectilePool.new()
	add_child(pool)
	pool.set_physics_process(false)
	var battle: GroundBattle = GroundBattle.new()
	battle.projectile_pool = pool
	add_child(battle)
	battle.setup(def, seed_value)
	for x: float in LANES:
		battle.add_lane(PackedVector3Array([Vector3(x, 0, 1200), Vector3(x * 0.5, 0, 0), Vector3(x, 0, -1200)]))
	for lane: int in LANES.size():
		var x: float = LANES[lane]
		battle.add_capture_point(Vector3(x, 0, 900), 80.0, 20.0, Team.Faction.BLUE, lane)
		battle.add_capture_point(Vector3(x * 0.5, 0, 0), 80.0, 20.0, Team.Faction.NEUTRAL, lane)
		battle.add_capture_point(Vector3(x, 0, -900), 80.0, 20.0, Team.Faction.RED, lane)
	var view: GroundBattleView = GroundBattleView.new()
	add_child(view)
	view.set_process(false)
	view.bind(battle)
	battle.start()
	# Let the armies meet before sampling.
	for _i: int in 60 * 60:
		battle.step(DT)
	var frames: PackedFloat32Array = PackedFloat32Array()
	var tick_frames: PackedFloat32Array = PackedFloat32Array()
	var min_units: int = 1 << 30
	var eye: Vector3 = Vector3(0, 300, 600)
	for _i: int in roundi(seconds / DT):
		var ticks_before: int = battle.ticks
		var t0: int = Time.get_ticks_usec()
		battle.step(DT)
		view.refresh(0.5, eye)
		var ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
		frames.append(ms)
		if battle.ticks != ticks_before:
			tick_frames.append(ms)
		min_units = mini(min_units, battle.unit_count(Team.Faction.BLUE) + battle.unit_count(Team.Faction.RED))
	var tick_mean: float = _mean(tick_frames)
	var ok: bool = tick_mean <= budget and min_units >= 60
	var report: Dictionary = {
		"ground_units_min": min_units,
		"frame_mean_ms": snappedf(_mean(frames), 0.001),
		"frame_p99_ms": snappedf(_percentile(frames, 0.99), 0.001),
		"tick_frame_mean_ms": snappedf(tick_mean, 0.001),
		"drawn": view.drawn_count,
		"pool_targets": pool.target_count(),
		"front_balance": snappedf(battle.front_balance(), 0.001),
		"budget_ms": budget,
		"cpu": OS.get_processor_name(),
		"godot": Engine.get_version_info().string,
	}
	print(JSON.stringify(report))
	get_tree().quit(0 if ok else 1)


func _mean(values: PackedFloat32Array) -> float:
	if values.is_empty():
		return 0.0
	var sum: float = 0.0
	for v: float in values:
		sum += v
	return sum / float(values.size())


func _percentile(values: PackedFloat32Array, q: float) -> float:
	if values.is_empty():
		return 0.0
	var sorted: PackedFloat32Array = values.duplicate()
	sorted.sort()
	return sorted[clampi(int(q * float(sorted.size() - 1)), 0, sorted.size() - 1)]
