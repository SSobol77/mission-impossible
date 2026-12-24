# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Turntable frames of one model for art review (M4-10, art bible §10). Shows the model at three
## quarter view, rotating once about +Y, with its looping engine animation playing; with
## TURNTABLE_ANIM set, that action (e.g. gear_down) is played from the first frame. Needs a renderer:
##   xvfb-run -a godot --rendering-driver opengl3 --resolution 480x360 --path . \
##     res://tools/turntable.tscn -- --model res://assets/aircraft/blue/scout_t1/ac_blu_scout_t1.glb \
##     --out /tmp/tt/scout_t1 --frames 48
## Writes <out>_000.png .. <out>_<frames-1>.png; tools/turntable.sh turns them into a GIF.
extends Node3D

const WARMUP_FRAMES: int = 4
const ENGINE_ANIMATIONS: Array[StringName] = [&"prop_spin", &"exhaust_pulse"]

var _model_path: String = ""
var _out: String = "/tmp/turntable"
var _frames: int = 48
var _frame: int = -WARMUP_FRAMES
var _pivot: Node3D = Node3D.new()
var _failed: bool = false


func _ready() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	_model_path = _arg(args, "--model", "")
	_out = _arg(args, "--out", _out)
	_frames = maxi(1, int(_arg(args, "--frames", str(_frames))))
	var scene: PackedScene = load(_model_path) as PackedScene
	if scene == null:
		push_error("turntable: cannot load %s" % _model_path)
		get_tree().quit(1)
		return
	add_child(_pivot)
	var model: Node3D = scene.instantiate() as Node3D
	_pivot.add_child(model)
	_play_animations(model, OS.get_environment("TURNTABLE_ANIM"))
	var radius: float = _radius(model)
	var camera: Camera3D = Camera3D.new()
	camera.fov = 40.0
	var distance: float = radius / tan(deg_to_rad(camera.fov * 0.5)) * 0.9
	camera.position = Vector3(0.0, distance * 0.45, distance * 0.89)
	add_child(camera)
	camera.look_at(Vector3.ZERO)
	camera.current = true
	_environment()
	print("turntable: %s, radius %.1f m, %d frames" % [_model_path, radius, _frames])


func _arg(args: PackedStringArray, key: String, fallback: String) -> String:
	var i: int = args.find(key)
	return args[i + 1] if i >= 0 and i + 1 < args.size() else fallback


func _play_animations(model: Node3D, action: String) -> void:
	var players: Array[Node] = model.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		return
	var player: AnimationPlayer = players[0] as AnimationPlayer
	for engine: StringName in ENGINE_ANIMATIONS:
		if player.has_animation(engine):
			player.get_animation(engine).loop_mode = Animation.LOOP_LINEAR
			player.play(engine)
	if action != "" and player.has_animation(action):
		# A second player runs the action so the engine loop keeps going.
		var second: AnimationPlayer = AnimationPlayer.new()
		second.root_node = player.root_node
		player.get_parent().add_child(second)
		second.add_animation_library(&"", player.get_animation_library(&""))
		second.play(StringName(action))


func _radius(model: Node3D) -> float:
	var r: float = 1.0
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		var aabb: AABB = mi.global_transform * mi.get_aabb()
		r = maxf(r, aabb.position.length())
		r = maxf(r, aabb.end.length())
	return r


func _environment() -> void:
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, -35.0, 0.0)
	add_child(sun)
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("9fb7c9")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.75, 0.8)
	var world: WorldEnvironment = WorldEnvironment.new()
	world.environment = env
	add_child(world)


func _process(_delta: float) -> void:
	if _model_path == "":
		return
	# The viewport texture holds the frame drawn after the previous call: save it as frame _frame - 1.
	if _frame >= 1:
		var image: Image = get_viewport().get_texture().get_image()
		if image.save_png("%s_%03d.png" % [_out, _frame - 1]) != OK:
			_failed = true
	if _frame >= _frames:
		print("turntable: wrote %d frames to %s_*.png" % [_frames, _out])
		get_tree().quit(1 if _failed else 0)
		return
	_pivot.rotation.y = TAU * float(maxi(_frame, 0)) / float(_frames)
	_frame += 1
