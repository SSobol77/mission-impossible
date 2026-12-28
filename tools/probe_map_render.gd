# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Map render budget probe (docs/assets/15-mission-maps.md §5): renders each map without units from a
## set of camera poses (HIGH band over the centre and the four playable corners looking across the map,
## LOW band along the diagonals) and reports the worst draw calls and primitives per map.
## Needs a real renderer: xvfb-run -a godot --rendering-driver opengl3 --resolution 1280x720 --path .
## res://tools/probe_map_render.tscn. PROBE_MAPS=res://a/map.tscn,res://b/map.tscn overrides the map list
## (default: every content/missions/m0*/map.tscn of Act I). PROBE_SCREENSHOT_DIR=/dir saves every pose
## as <mission>_<pose>.png for art review. Exit 1 if a map exceeds its budget. The graphics tier is
## pinned to HIGH (two shadow splits, the worst case) unless PROBE_TIER=low|medium|high says otherwise.
extends Node

## The map's share of the scene budget (docs/07 §3: 150 draw calls and 150k triangles on MEDIUM);
## the rest is left to aircraft, ground units, effects and the HUD.
const DRAW_CALL_BUDGET: int = 100
const PRIMITIVE_BUDGET: int = 100000
const DEFAULT_MAPS: PackedStringArray = [
	"res://content/missions/m00/map.tscn",
	"res://content/missions/m01/map.tscn",
	"res://content/missions/m02/map.tscn",
	"res://content/missions/m03/map.tscn",
	"res://content/missions/m04/map.tscn",
	"res://content/missions/m05/map.tscn",
]
const WARMUP_FRAMES: int = 4
const SAMPLE_FRAMES: int = 3
## Poses as (position, look-at target); the playable area is 4 x 4 km around the origin.
const POSES: Array[Array] = [
	[Vector3(0, 300, 1900), Vector3(0, 0, 0)],
	[Vector3(1800, 300, 1800), Vector3(0, 0, 0)],
	[Vector3(-1800, 300, 1800), Vector3(0, 0, 0)],
	[Vector3(1800, 300, -1800), Vector3(0, 0, 0)],
	[Vector3(-1800, 300, -1800), Vector3(0, 0, 0)],
	[Vector3(0, 300, 0), Vector3(0, 0, -1200)],
	[Vector3(1500, 30, 1500), Vector3(0, 10, 0)],
	[Vector3(-1500, 30, -1500), Vector3(0, 10, 0)],
]

var _maps: PackedStringArray = DEFAULT_MAPS
var _map_index: int = -1
var _pose: int = 0
var _frame: int = 0
var _map: Node3D
var _camera: Camera3D
var _worst_draw_calls: int = 0
var _worst_primitives: int = 0
var _worst_pose: int = 0
var _failed: bool = false


func _ready() -> void:
	var env_maps: String = OS.get_environment("PROBE_MAPS")
	if env_maps != "":
		_maps = env_maps.split(",", false)
	var tier_name: String = OS.get_environment("PROBE_TIER")
	var tier: int = QualityProfile.Tier.HIGH
	if tier_name != "":
		tier = Quality.SETTING_NAMES.find(StringName(tier_name))
	Quality.set_session_tier(tier if tier >= 0 else QualityProfile.Tier.HIGH)
	print("probe_map_render: tier %s" % QualityProfile.Tier.keys()[Quality.current_tier()])
	_camera = Camera3D.new()
	_camera.fov = 50.0
	_camera.near = 1.0
	_camera.far = 6000.0
	add_child(_camera)
	_next_map()


func _process(_delta: float) -> void:
	if _map == null:
		return
	_frame += 1
	if _frame <= WARMUP_FRAMES:
		return
	var calls: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var prims: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	if calls > _worst_draw_calls:
		_worst_draw_calls = calls
		_worst_pose = _pose
	_worst_primitives = maxi(_worst_primitives, prims)
	if _frame < WARMUP_FRAMES + SAMPLE_FRAMES:
		return
	_save_screenshot()
	_pose += 1
	if _pose < POSES.size():
		_place_camera()
		return
	_report()
	_next_map()


func _next_map() -> void:
	if _map != null:
		_map.queue_free()
		_map = null
	_map_index += 1
	if _map_index >= _maps.size():
		get_tree().quit(1 if _failed else 0)
		return
	var scene: PackedScene = load(_maps[_map_index]) as PackedScene
	if scene == null:
		push_error("probe_map_render: cannot load %s" % _maps[_map_index])
		_failed = true
		_next_map.call_deferred()
		return
	_map = scene.instantiate() as Node3D
	add_child(_map)
	MapWoods.add_to(_map)
	_pose = 0
	_worst_draw_calls = 0
	_worst_primitives = 0
	_worst_pose = 0
	_place_camera()


func _place_camera() -> void:
	_frame = 0
	var pose: Array = POSES[_pose]
	var from: Vector3 = pose[0]
	var to: Vector3 = pose[1]
	_camera.global_transform = Transform3D(Basis.IDENTITY, from).looking_at(to, Vector3.UP)
	_camera.current = true


func _save_screenshot() -> void:
	var dir: String = OS.get_environment("PROBE_SCREENSHOT_DIR")
	if dir == "":
		return
	var mission: String = _maps[_map_index].get_base_dir().get_file()
	get_viewport().get_texture().get_image().save_png("%s/%s_%d.png" % [dir, mission, _pose])


func _report() -> void:
	var ok: bool = _worst_draw_calls <= DRAW_CALL_BUDGET and _worst_primitives <= PRIMITIVE_BUDGET
	_failed = _failed or not ok
	print(
		(
			(
				'{"map_render": "%s", "renderer": "%s", "max_draw_calls": %d, "draw_call_budget": %d, '
				+ '"max_primitives": %d, "primitive_budget": %d, "worst_pose": %d, "ok": %s}'
			)
			% [
				_maps[_map_index],
				RenderingServer.get_current_rendering_method(),
				_worst_draw_calls,
				DRAW_CALL_BUDGET,
				_worst_primitives,
				PRIMITIVE_BUDGET,
				_worst_pose,
				"true" if ok else "false",
			]
		)
	)
