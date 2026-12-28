# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Cost of the collision detection for the piloted aircraft (M8-36, budget 0.2 ms per frame): on every map the
## aircraft flies low over the obstacles, one CrashDetector update per tick, warning included.
## Run: godot --headless --path . res://tools/probe_collisions.tscn
## Env: PROBE_BUDGET_MS (fail threshold, default 0.2). Prints one JSON line per map; exit 1 over budget.
extends Node

const AIRCRAFT: String = "res://src/flight/aircraft.tscn"
const TICKS: int = 1500
const DT: float = 1.0 / 60.0


func _ready() -> void:
	var budget: float = 0.2
	if OS.has_environment("PROBE_BUDGET_MS"):
		budget = OS.get_environment("PROBE_BUDGET_MS").to_float()
	var worst: float = 0.0
	for root: String in ["res://content/missions", "res://content/maps"]:
		for key: String in DirAccess.get_directories_at(root):
			var path: String = root.path_join(key).path_join(CollisionMapDef.FILE_NAME)
			if ResourceLoader.exists(path):
				var woods_path: String = root.path_join(key).path_join(WoodsDef.FILE_NAME)
				var woods: WoodsDef = load(woods_path) as WoodsDef if ResourceLoader.exists(woods_path) else null
				worst = maxf(worst, _measure(key, load(path) as CollisionMapDef, woods))
	print(JSON.stringify({"worst_mean_ms": worst, "budget_ms": budget, "cpu": OS.get_processor_name()}))
	get_tree().quit(0 if worst <= budget else 1)


## Mean cost per tick in milliseconds.
func _measure(key: String, solid: CollisionMapDef, woods: WoodsDef) -> float:
	var started: int = Time.get_ticks_usec()
	var field: ObstacleField = ObstacleField.new(solid, woods)
	var build_ms: float = (Time.get_ticks_usec() - started) / 1000.0
	var aircraft: Aircraft = (load(AIRCRAFT) as PackedScene).instantiate()
	add_child(aircraft)
	aircraft.set_physics_process(false)
	aircraft.flight.use_map(solid)
	aircraft.set_collisions(field)
	# Damage and contacts must not end the measurement.
	aircraft.health.is_replica = true
	var spent: int = 0
	var slowest: int = 0
	for i: int in TICKS:
		# From obstacle to obstacle, just above the ground.
		var at: int = (i / 5 * 7 % solid.obstacle_count()) * CollisionMapDef.FLOATS_PER_OBSTACLE
		aircraft.flight.position = Vector3(solid.obstacles[at] + 12.0, 0.0, solid.obstacles[at + 2] + 40.0)
		aircraft.flight.position.y = aircraft.flight.surface_at(solid.obstacles[at], solid.obstacles[at + 2]) + 12.0
		var before: int = Time.get_ticks_usec()
		aircraft.crash.update(aircraft, DT)
		var cost: int = Time.get_ticks_usec() - before
		spent += cost
		slowest = maxi(slowest, cost)
	aircraft.free()
	var mean_ms: float = spent / 1000.0 / TICKS
	var report: Dictionary = {
		"map": key,
		"obstacles": solid.obstacle_count(),
		"build_ms": build_ms,
		"mean_ms": mean_ms,
		"slowest_ms": slowest / 1000.0,
	}
	print(JSON.stringify(report))
	return mean_ms
