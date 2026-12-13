# SPDX-License-Identifier: GPL-2.0-only
## Aircraft node: owns a FlightModel, feeds it one ControlIntent per physics tick from its
## InputSource and maps the kinematic state onto the node transform.
##
## Gameplay (FlightModel.step) runs only in `_physics_process`; `_process` animates presentation
## (propeller speed). The transform written each tick is smoothed by Godot's physics
## interpolation, which is enabled project-wide.
## Contract for the Model child: a `Propeller` node and an AnimationPlayer with `prop_spin`
## (docs/assets/12-vfx-animation-video.md §5).
class_name Aircraft
extends Node3D

## Forwarded from FlightModel so scene-level consumers (HUD, audio, camera) need no model access.
signal out_of_bounds_warning(active: bool)
signal band_changed(old_band: AltitudeBand.Band, new_band: AltitudeBand.Band)
signal band_change_started(from_band: AltitudeBand.Band, to_band: AltitudeBand.Band)
signal band_request_rejected(direction: int)

const PROP_ANIMATION: StringName = &"prop_spin"
## Propeller revolutions per second at cruise speed (presentation only).
const PROP_REVS_AT_CRUISE: float = 6.0

@export var definition: AircraftDef
@export var band_heights: AltitudeBandsDef
## Optional; null = unbounded.
@export var mission_bounds: MissionBoundsDef

var flight: FlightModel
## Hit-test record refreshed every tick; missions register it with the ProjectilePool.
var combat_target: CombatTarget
var input_source: InputSource = NullInputSource.new()
var tick: int = 0

var _anim: AnimationPlayer

@onready var health: Health = $Health
@onready var _model: Node3D = $Model
@onready var _collision_shape: CollisionShape3D = $Hitbox/CollisionShape3D


func _ready() -> void:
	assert(definition != null and band_heights != null, "Aircraft needs definition and band_heights")
	var errors: PackedStringArray = definition.validate()
	if not errors.is_empty():
		push_error("Aircraft %s: invalid definition: %s" % [definition.id, ", ".join(errors)])
	flight = FlightModel.new(definition, band_heights, mission_bounds)
	health.configure(float(definition.max_hp), float(definition.armor), definition.team)
	combat_target = CombatTarget.new(health, definition.collision_radius, flight.effective_band(), Vector2.ZERO)
	flight.out_of_bounds_warning.connect(out_of_bounds_warning.emit)
	flight.band_changed.connect(band_changed.emit)
	flight.band_change_started.connect(band_change_started.emit)
	flight.band_request_rejected.connect(band_request_rejected.emit)
	var sphere: SphereShape3D = SphereShape3D.new()
	sphere.radius = definition.collision_radius
	_collision_shape.shape = sphere
	_anim = _find_animation_player(_model)
	if _anim != null and _anim.has_animation(PROP_ANIMATION):
		_anim.get_animation(PROP_ANIMATION).loop_mode = Animation.LOOP_LINEAR
		_anim.play(PROP_ANIMATION)
	place(Vector2(global_position.x, global_position.z), 0.0)


## Teleports the aircraft (mission start, respawn) without interpolating from the old pose.
func place(ground_pos: Vector2, heading: float) -> void:
	flight.reset(ground_pos, heading)
	tick = 0
	combat_target.reset(ground_pos, flight.effective_band())
	_apply_state()
	reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	var intent: ControlIntent = input_source.poll(tick)
	flight.step(intent, delta)
	tick += 1
	combat_target.update(Vector2(flight.position.x, flight.position.z), flight.effective_band())
	_apply_state()


func _process(_delta: float) -> void:
	if _anim != null and definition.cruise_speed > 0.0:
		# prop_spin is authored at 1 rev/s.
		_anim.speed_scale = PROP_REVS_AT_CRUISE * flight.speed / definition.cruise_speed


## Basis from heading/pitch/bank: yaw = -heading (heading is clockwise from above, forward = -Z),
## pitch positive = nose up, bank positive = right wing down (roll about -Z).
static func basis_for(heading: float, pitch: float, bank: float) -> Basis:
	return Basis.from_euler(Vector3(deg_to_rad(pitch), deg_to_rad(-heading), deg_to_rad(-bank)))


func _apply_state() -> void:
	global_transform = Transform3D(basis_for(flight.heading, flight.pitch, flight.bank), flight.position)


static func _find_animation_player(root: Node) -> AnimationPlayer:
	var found: Array[Node] = root.find_children("*", "AnimationPlayer", true, false)
	return found[0] as AnimationPlayer if not found.is_empty() else null
