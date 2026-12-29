# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Greyscale screenshot check of the faction models at minimum zoom (M4-07, art bible §9). Places
## the Red models in the front row and their Blue counterparts behind, looks at them with the chase
## camera's pitch and field of view from the farthest gameplay distance and saves the frame in colour
## and in greyscale. Needs a renderer:
##   LINEUP=air xvfb-run -a godot --rendering-driver opengl3 --resolution 2340x1080 --path . \
##     res://tools/silhouette_lineup.tscn -- --out /tmp/lineup_air
## LINEUP=air: aircraft at the HIGH band camera distance (66 m). LINEUP=ground: ground units seen
## from an aircraft in the HIGH band (300 m) plus that camera distance. Writes <out>.png and
## <out>_grey.png.
extends Node3D

const FRAMES: int = 30
const AIR_RED: Array[String] = [
	"res://assets/aircraft/red/scout_t1/ac_red_scout_t1.glb",
	"res://assets/aircraft/red/fighter_t1/ac_red_fighter_t1.glb",
	"res://assets/aircraft/red/bomber_t1/ac_red_bomber_t1.glb",
]
const AIR_BLUE: Array[String] = [
	"res://assets/aircraft/blue/scout_t1/ac_blu_scout_t1.glb",
	"res://assets/aircraft/blue/fighter_t1_la/ac_blu_fighter_t1_la.glb",
	"res://assets/aircraft/blue/bomber_t1/ac_blu_bomber_t1.glb",
]
const GROUND_RED: Array[String] = [
	"res://assets/ground/vehicles/heavy_tank/gu_neu_heavy_tank.glb",
	"res://assets/ground/vehicles/battle_tank/gu_neu_battle_tank.glb",
	"res://assets/ground/vehicles/apc/gu_neu_apc.glb",
	"res://assets/ground/vehicles/truck/gu_neu_truck.glb",
	"res://assets/ground/vehicles/aa_tank/gu_neu_aa_tank.glb",
	"res://assets/ground/red/sam/gu_red_sam_site.glb",
	"res://assets/ground/red/radar/gu_red_radar.glb",
]
const GROUND_BLUE: Array[String] = [
	"res://assets/ground/vehicles/recon_tank/gu_neu_recon_tank.glb",
	"res://assets/ground/vehicles/amphibious_tank/gu_neu_amphibious_tank.glb",
	"res://assets/ground/vehicles/armoured_car/gu_neu_armoured_car.glb",
]

var _frame: int = 0
var _out: String = "/tmp/lineup"


func _ready() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var i: int = args.find("--out")
	if i >= 0 and i + 1 < args.size():
		_out = args[i + 1]
	var ground: bool = OS.get_environment("LINEUP") == "ground"
	var rig: CameraRig = (load("res://src/flight/camera_rig.tscn") as PackedScene).instantiate() as CameraRig
	var bands: AltitudeBandsDef = load("res://content/flight/altitude_bands.tres") as AltitudeBandsDef
	var spacing: float = 16.0 if ground else 30.0
	_row(GROUND_RED if ground else AIR_RED, -spacing * 0.5, spacing)
	_row(GROUND_BLUE if ground else AIR_BLUE, spacing * 0.5, spacing)
	var distance: float = rig.distance_high + (bands.high_height if ground else 0.0) / sin(deg_to_rad(rig.pitch_deg))
	var pitch: float = deg_to_rad(rig.pitch_deg)
	var camera: Camera3D = Camera3D.new()
	camera.fov = (rig.get_node("Camera3D") as Camera3D).fov
	camera.position = Vector3(0.0, sin(pitch) * distance, cos(pitch) * distance)
	add_child(camera)
	camera.look_at(Vector3.ZERO)
	camera.current = true
	print(
		"lineup %s: camera distance %.0f m, pitch %.0f deg" % ["ground" if ground else "air", distance, rig.pitch_deg]
	)
	rig.free()
	_environment(ground)


func _row(paths: Array[String], z: float, spacing: float) -> void:
	for k: int in paths.size():
		var model: Node3D = (load(paths[k]) as PackedScene).instantiate() as Node3D
		model.position = Vector3((k - (paths.size() - 1) * 0.5) * spacing, 0.0, z)
		add_child(model)


func _environment(ground: bool) -> void:
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55.0, -30.0, 0.0)
	add_child(sun)
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("6e8b3d")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.7, 0.75)
	var world: WorldEnvironment = WorldEnvironment.new()
	world.environment = env
	add_child(world)
	# Grass field under the lineup (aircraft fly 120 m above it: it only sets the backdrop colour).
	var field: MeshInstance3D = MeshInstance3D.new()
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(4000.0, 4000.0)
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = Color("93a35a")
	material.roughness = 1.0
	plane.material = material
	field.mesh = plane
	field.position.y = -0.05 if ground else -120.0
	add_child(field)


func _process(_delta: float) -> void:
	_frame += 1
	if _frame < FRAMES:
		return
	var image: Image = get_viewport().get_texture().get_image()
	var err: Error = image.save_png(_out + ".png")
	image.convert(Image.FORMAT_L8)
	var err_grey: Error = image.save_png(_out + "_grey.png")
	print("lineup: %s.png %s, %s_grey.png %s" % [_out, error_string(err), _out, error_string(err_grey)])
	get_tree().quit(0 if err == OK and err_grey == OK else 1)
