# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Presentation of an aircraft model (M4-10, art bible §4, docs/assets/12 §5): the LOD0 model with
## an optional LOD1 child switched by visibility range (no per-frame code), the engine loop
## (`prop_spin` or `exhaust_pulse`) at a speed that follows the airspeed.
##
## Damage never changes the paint (M8-66): the clan must stay readable. Smoke and fire show it (`DamageFx`).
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
## Aircraft with a `PowerPlant` (M8-86): slow blades turn on the screen as fast as they are. Faster ones would seem to
## stand or to run backwards between two frames, so their way is squeezed into SHOWN_REVS and a disc of blurred blades
## appears, which gets denser with the revolutions.
const TRUE_REVS: float = 1.5
const FAST_REVS: float = 45.0
const SHOWN_REVS: float = 9.0
const BLUR_REVS: Vector2 = Vector2(6.0, 40.0)
const BLUR_ALPHA: float = 0.3
const BLUR_COLOR: Color = Color(0.16, 0.17, 0.18)
const PROPELLER_NAME: String = "Propeller*"
## Animation of a gear scene (tools/gen_landing_gear.py), and how long the wheels stay out after the start.
const GEAR_ANIMATION: StringName = &"gear_up"
const GEAR_DELAY_S: float = 0.8
const GEAR_NAME: StringName = &"LandingGear"
const LOD1_NAME: StringName = &"ModelLOD1"
## Hysteresis (m) around the LOD switch so a unit on the boundary does not flicker.
const LOD_MARGIN: float = 10.0

var model: Node3D
## Null when the definition has no LOD1 model.
var lod1: Node3D
## Extended or folding landing gear; null in flight and for fixed wheels.
var gear: Node3D

var _players: Array[AnimationPlayer] = []
var _engine_rates: Array[float] = []
var _blur: StandardMaterial3D


## Binds the model and, when given, instantiates `lod1_scene` under it: LOD0 meshes draw up to
## `lod1_distance` from the camera, LOD1 meshes from there on.
func setup(p_model: Node3D, lod1_scene: PackedScene, lod1_distance: float) -> void:
	model = p_model
	if lod1_scene != null:
		lod1 = lod1_scene.instantiate() as Node3D
		lod1.name = LOD1_NAME
		for mesh: MeshInstance3D in mesh_instances(model):
			mesh.visibility_range_end = lod1_distance
			mesh.visibility_range_end_margin = LOD_MARGIN
		var far: Array[MeshInstance3D] = mesh_instances(lod1)
		for mesh: MeshInstance3D in far:
			mesh.visibility_range_begin = lod1_distance
			mesh.visibility_range_begin_margin = LOD_MARGIN
		model.add_child(lod1)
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


## Shows engines as they turn: revolutions of the propeller, or the power of a jet as `spin` (0 .. 1).
func show_engine(plant: PowerPlant) -> void:
	if plant.is_jet:
		for i: int in _players.size():
			_players[i].speed_scale = _engine_rates[i] * plant.spin * 1.5
		return
	var revs: float = plant.rpm() / 60.0
	var shown: float = shown_revs(revs)
	for player: AnimationPlayer in _players:
		player.speed_scale = shown
	if _blur == null:
		_add_blur()
	_blur.albedo_color = Color(BLUR_COLOR, BLUR_ALPHA * clampf(inverse_lerp(BLUR_REVS.x, BLUR_REVS.y, revs), 0.0, 1.0))


## Revolutions per second on the screen for those of the propeller; grows evenly, so faster always looks faster.
static func shown_revs(revs: float) -> float:
	if revs <= TRUE_REVS:
		return maxf(revs, 0.0)
	return lerpf(TRUE_REVS, SHOWN_REVS, (revs - TRUE_REVS) / (FAST_REVS - TRUE_REVS))


## A disc in the plane of every propeller; it does not turn with the blades.
func _add_blur() -> void:
	_blur = StandardMaterial3D.new()
	_blur.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_blur.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_blur.cull_mode = BaseMaterial3D.CULL_DISABLED
	_blur.albedo_color = Color(BLUR_COLOR, 0.0)
	for node: Node in model.find_children(PROPELLER_NAME, "MeshInstance3D", true, false):
		var blades: MeshInstance3D = node as MeshInstance3D
		var box: AABB = blades.mesh.get_aabb()
		var radius: float = maxf(maxf(box.end.x, box.end.y), -minf(box.position.x, box.position.y))
		var disc: MeshInstance3D = MeshInstance3D.new()
		var shape: CylinderMesh = CylinderMesh.new()
		shape.top_radius = radius
		shape.bottom_radius = radius
		shape.height = 0.01
		shape.radial_segments = 32
		shape.rings = 0
		shape.cap_bottom = false
		disc.name = "Blur"
		disc.mesh = shape
		disc.material_override = _blur
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		disc.position = blades.position
		disc.rotation.x = PI * 0.5
		blades.get_parent().add_child(disc)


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
