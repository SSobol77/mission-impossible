# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Biome kit review probe (M7-01): renders each Act II-IV kit scene (tools/gen_biome_kits.py) from four
## oblique overview poses at the HIGH band and one close pose per landmark, and reports the worst draw
## calls and primitives per kit against the map share of the scene budget (docs/07 §3).
## Needs a real renderer: xvfb-run -a godot --rendering-driver opengl3 --resolution 1280x720 --path .
## res://tools/probe_biome_kits.tscn. PROBE_KITS=iron_valley,ash_coast overrides the kit list;
## PROBE_SCREENSHOT_DIR=/dir saves every pose as <biome>_<pose>.png for art review; PROBE_TIER=low|medium|high
## (default high). The last pose of each kit is a prop line-up (every prop of the kit in rows on a plain
## ground plane, the kit itself hidden) for art review; it does not count toward the budget.
## Exit 1 if a kit exceeds its budget.
extends Node

const DRAW_CALL_BUDGET: int = 100
const PRIMITIVE_BUDGET: int = 100000
const DEFAULT_KITS: PackedStringArray = ["iron_valley", "ash_coast", "red_citadel"]
const WARMUP_FRAMES: int = 4
const SAMPLE_FRAMES: int = 3
## Overview poses (position, look-at) around the 1 x 1 km sample tile, HIGH band (300 m) above the ground.
const OVERVIEWS: Array[Array] = [
	[Vector3(0, 320, 700), Vector3(0, 0, 0)],
	[Vector3(700, 320, 0), Vector3(0, 0, 0)],
	[Vector3(0, 320, -700), Vector3(0, 0, 0)],
	[Vector3(-700, 320, 0), Vector3(0, 0, 0)],
]
## Close pose offset from a landmark origin, and the look-at lift.
const CLOSE_OFFSET: Vector3 = Vector3(110, 70, 130)
const CLOSE_LIFT: float = 12.0
const LINEUP_COLUMNS: int = 8
const LINEUP_SPACING_M: float = 30.0
const LINEUP_ORIGIN: Vector3 = Vector3(0, 2000, 0)

var _kits: PackedStringArray = DEFAULT_KITS
var _kit_index: int = -1
var _poses: Array[Array] = []
var _pose: int = 0
var _frame: int = 0
var _kit: Node3D
var _lineup: Node3D
var _camera: Camera3D
var _worst_draw_calls: int = 0
var _worst_primitives: int = 0
var _failed: bool = false


func _ready() -> void:
	var env_kits: String = OS.get_environment("PROBE_KITS")
	if env_kits != "":
		_kits = env_kits.split(",", false)
	var tier_name: String = OS.get_environment("PROBE_TIER")
	var tier: int = QualityProfile.Tier.HIGH
	if tier_name != "":
		tier = Quality.SETTING_NAMES.find(StringName(tier_name))
	Quality.set_session_tier(tier if tier >= 0 else QualityProfile.Tier.HIGH)
	_camera = Camera3D.new()
	_camera.fov = 50.0
	_camera.near = 1.0
	_camera.far = 6000.0
	add_child(_camera)
	_next_kit()


func _process(_delta: float) -> void:
	if _kit == null:
		return
	_frame += 1
	if _frame <= WARMUP_FRAMES:
		return
	if _lineup != null:
		_save_screenshot()
		_lineup.queue_free()
		_lineup = null
		_report()
		_next_kit()
		return
	_worst_draw_calls = maxi(
		_worst_draw_calls, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	)
	_worst_primitives = maxi(
		_worst_primitives, int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	)
	if _frame < WARMUP_FRAMES + SAMPLE_FRAMES:
		return
	_save_screenshot()
	_pose += 1
	if _pose < _poses.size():
		_place_camera()
		return
	_show_lineup()


func _next_kit() -> void:
	if _kit != null:
		_kit.queue_free()
		_kit = null
	_kit_index += 1
	if _kit_index >= _kits.size():
		get_tree().quit(1 if _failed else 0)
		return
	var biome: String = _kits[_kit_index]
	var scene: PackedScene = load("res://assets/env/%s/env_neu_%s_kit.tscn" % [biome, biome]) as PackedScene
	if scene == null:
		push_error("probe_biome_kits: no kit scene for %s" % biome)
		_failed = true
		_next_kit.call_deferred()
		return
	_kit = scene.instantiate() as Node3D
	add_child(_kit)
	_camera.far = 6000.0
	_poses = OVERVIEWS.duplicate()
	for landmark: Node in _kit.get_node("Landmarks").get_children():
		var origin: Vector3 = (landmark as Node3D).position
		_poses.append([origin + CLOSE_OFFSET, origin + Vector3(0, CLOSE_LIFT, 0)])
	_pose = 0
	_worst_draw_calls = 0
	_worst_primitives = 0
	_place_camera()


func _place_camera() -> void:
	_frame = 0
	var from: Vector3 = _poses[_pose][0]
	var to: Vector3 = _poses[_pose][1]
	_camera.global_transform = Transform3D(Basis.IDENTITY, from).looking_at(to, Vector3.UP)
	_camera.current = true


## Every prop of the kit once, in rows above the map (the kit is hidden), lit by the kit's sun and sky.
func _show_lineup() -> void:
	_lineup = Node3D.new()
	add_child(_lineup)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(LINEUP_COLUMNS + 1, 3) * LINEUP_SPACING_M
	ground.mesh = plane
	var ground_material := StandardMaterial3D.new()
	ground_material.albedo_color = Color(0.42, 0.42, 0.4)
	ground.material_override = ground_material
	ground.position = LINEUP_ORIGIN + Vector3((LINEUP_COLUMNS - 1) * 0.5, 0, 0.5) * LINEUP_SPACING_M
	_lineup.add_child(ground)
	var index: int = 0
	for child: Node in _kit.get_node("Props").get_children():
		var prop: Node3D = (child as PropScatter).prop_scene.instantiate() as Node3D
		var column: int = index % LINEUP_COLUMNS
		var row: int = index / LINEUP_COLUMNS
		prop.position = LINEUP_ORIGIN + Vector3(column, 0, row) * LINEUP_SPACING_M
		prop.rotation_degrees = Vector3(0, 35, 0)
		_lineup.add_child(prop)
		index += 1
	for section: String in ["Terrain", "Props", "Landmarks"]:
		(_kit.get_node(section) as Node3D).visible = false
	var centre: Vector3 = ground.position
	_camera.global_transform = Transform3D(Basis.IDENTITY, centre + Vector3(0, 55, 95)).looking_at(
		centre + Vector3(0, 4, 5), Vector3.UP
	)
	_camera.far = 1000.0
	_frame = 0
	_pose = _poses.size()


func _save_screenshot() -> void:
	var dir: String = OS.get_environment("PROBE_SCREENSHOT_DIR")
	if dir == "":
		return
	get_viewport().get_texture().get_image().save_png("%s/%s_%d.png" % [dir, _kits[_kit_index], _pose])


func _report() -> void:
	var ok: bool = _worst_draw_calls <= DRAW_CALL_BUDGET and _worst_primitives <= PRIMITIVE_BUDGET
	_failed = _failed or not ok
	print(
		(
			(
				'{"biome_kit": "%s", "tier": "%s", "renderer": "%s", "max_draw_calls": %d, "draw_call_budget": %d, '
				+ '"max_primitives": %d, "primitive_budget": %d, "poses": %d, "ok": %s}'
			)
			% [
				_kits[_kit_index],
				QualityProfile.Tier.keys()[Quality.current_tier()],
				RenderingServer.get_current_rendering_method(),
				_worst_draw_calls,
				DRAW_CALL_BUDGET,
				_worst_primitives,
				PRIMITIVE_BUDGET,
				_poses.size(),
				"true" if ok else "false",
			]
		)
	)
