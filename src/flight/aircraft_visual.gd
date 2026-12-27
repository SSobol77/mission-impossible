# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Presentation of an aircraft model (M4-10, art bible §4, docs/assets/12 §5): the LOD0 model with
## an optional LOD1 child switched by visibility range (no per-frame code), the engine loop
## (`prop_spin` or `exhaust_pulse`) at a speed that follows the airspeed, and the charred `_dmg`
## material state below a HP ratio (a material override on every mesh, no extra mesh).
##
## Owned by `Aircraft`; called from `_ready` and `_process` only. It never changes gameplay state.
class_name AircraftVisual
extends RefCounted

const PROP_ANIMATION: StringName = &"prop_spin"
const EXHAUST_ANIMATION: StringName = &"exhaust_pulse"
## Propeller revolutions per second at cruise speed (`prop_spin` is authored at 1 rev/s).
const PROP_REVS_AT_CRUISE: float = 6.0
## Exhaust pulse rate multiplier at cruise speed (`exhaust_pulse` is authored at 2.5 Hz).
const EXHAUST_RATE_AT_CRUISE: float = 1.0
## Animation of a gear scene (tools/gen_landing_gear.py), and how long the wheels stay out after the start.
const GEAR_ANIMATION: StringName = &"gear_up"
const GEAR_DELAY_S: float = 0.8
const GEAR_NAME: StringName = &"LandingGear"
const LOD1_NAME: StringName = &"ModelLOD1"
const DAMAGED_MATERIAL_PATH: String = "res://assets/palette/pal_neu_material_dmg.tres"
## A model with its own texture instead of the palette brings `<model>_dmg.tres` next to its LOD0 file.
const DAMAGED_SUFFIX: String = "_dmg.tres"
## Hysteresis (m) around the LOD switch so a unit on the boundary does not flicker.
const LOD_MARGIN: float = 10.0

var model: Node3D
## Null when the definition has no LOD1 model.
var lod1: Node3D
var damaged: bool = false
## Extended or folding landing gear; null in flight and for fixed wheels.
var gear: Node3D

var _players: Array[AnimationPlayer] = []
var _engine_rates: Array[float] = []
var _meshes: Array[MeshInstance3D] = []
## Loaded with the scene: loading and compiling it at the first damage froze the fight for about 1 s.
var _damaged_material: Material = load(DAMAGED_MATERIAL_PATH) as Material


## Binds the model and, when given, instantiates `lod1_scene` under it: LOD0 meshes draw up to
## `lod1_distance` from the camera, LOD1 meshes from there on.
func setup(
	p_model: Node3D, lod1_scene: PackedScene, lod1_distance: float, clan: Team.Faction = Team.Faction.NEUTRAL
) -> void:
	model = p_model
	var own_damaged: String = model.scene_file_path.get_basename() + DAMAGED_SUFFIX
	if model.scene_file_path != "" and ResourceLoader.exists(own_damaged):
		_damaged_material = load(own_damaged) as Material
		if clan != Team.Faction.NEUTRAL:
			_damaged_material = HomeSide.livery(_damaged_material, clan)
	_meshes = mesh_instances(model)
	if lod1_scene != null:
		lod1 = lod1_scene.instantiate() as Node3D
		lod1.name = LOD1_NAME
		for mesh: MeshInstance3D in _meshes:
			mesh.visibility_range_end = lod1_distance
			mesh.visibility_range_end_margin = LOD_MARGIN
		var far: Array[MeshInstance3D] = mesh_instances(lod1)
		for mesh: MeshInstance3D in far:
			mesh.visibility_range_begin = lod1_distance
			mesh.visibility_range_begin_margin = LOD_MARGIN
		model.add_child(lod1)
		_meshes.append_array(far)
	for node: Node in model.find_children("*", "AnimationPlayer", true, false):
		_start_engine(node as AnimationPlayer)


## Shows the extended wheels under the model and folds them away: the first seconds after a start (M8-47).
## Nothing for aircraft with fixed wheels. The folded gear is removed, so it costs nothing in flight.
func raise_gear(scene: PackedScene, clan: Team.Faction = Team.Faction.NEUTRAL) -> void:
	drop_gear()
	if scene == null:
		return
	gear = attach_gear(model, scene, clan)
	var player: AnimationPlayer = gear.get_node_or_null(^"AnimationPlayer") as AnimationPlayer
	if player == null or not player.has_animation(GEAR_ANIMATION):
		drop_gear()
		return
	var folding: Tween = gear.create_tween()
	folding.tween_interval(GEAR_DELAY_S)
	folding.tween_callback(player.play.bind(GEAR_ANIMATION))
	folding.tween_interval(player.get_animation(GEAR_ANIMATION).length)
	folding.tween_callback(drop_gear)


func drop_gear() -> void:
	if gear != null and is_instance_valid(gear):
		gear.queue_free()
	gear = null


## Puts the extended wheels under `aircraft_model`; also used by the hangar.
static func attach_gear(
	aircraft_model: Node3D, scene: PackedScene, clan: Team.Faction = Team.Faction.NEUTRAL
) -> Node3D:
	var out: Node3D = scene.instantiate() as Node3D
	out.name = GEAR_NAME
	HomeSide.paint(out, clan)
	aircraft_model.add_child(out)
	return out


## Engine animation speed for `speed_ratio` = airspeed / cruise speed.
func set_speed_ratio(speed_ratio: float) -> void:
	for i: int in _players.size():
		_players[i].speed_scale = _engine_rates[i] * maxf(speed_ratio, 0.0)


## Material of a damaged airframe, for `RenderWarmup`.
static func damaged_material() -> Material:
	return load(DAMAGED_MATERIAL_PATH) as Material


## Charred material on (HP below the definition's ratio) or off; no work when unchanged.
func set_damaged(on: bool) -> void:
	if on == damaged:
		return
	damaged = on
	for mesh: MeshInstance3D in _meshes:
		mesh.material_override = _damaged_material if on else null


## Animation players that run an engine loop (tests).
func engine_players() -> Array[AnimationPlayer]:
	return _players


static func mesh_instances(root: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if root is MeshInstance3D:
		out.append(root as MeshInstance3D)
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		out.append(node as MeshInstance3D)
	return out


func _start_engine(player: AnimationPlayer) -> void:
	var animation: StringName = &""
	var rate: float = 0.0
	if player.has_animation(PROP_ANIMATION):
		animation = PROP_ANIMATION
		rate = PROP_REVS_AT_CRUISE
	elif player.has_animation(EXHAUST_ANIMATION):
		animation = EXHAUST_ANIMATION
		rate = EXHAUST_RATE_AT_CRUISE
	else:
		return
	player.get_animation(animation).loop_mode = Animation.LOOP_LINEAR
	player.play(animation)
	_players.append(player)
	_engine_rates.append(rate)
