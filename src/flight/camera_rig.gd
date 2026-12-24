# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Chase camera (GDD §3, docs/backlog M1-06) with two views: ABOVE, oblique with the ground filling the screen, and
## BEHIND (M8-21), low behind the tail with the horizon in view. Switching glides from one to the other.
##
## Fixed pitch, yaw following the target heading through a critically damped spring, distance by
## altitude (closer at LOW), look-ahead in the flight direction and trauma-based screen shake.
## Presentation only: runs in `_process`, reads the target's *interpolated* transform so it is
## smooth at any render rate with the 60 Hz physics tick, and never mutates gameplay state.
## The rig's own physics interpolation is off because it is moved every rendered frame.
class_name CameraRig
extends Node3D

enum View { ABOVE = 0, BEHIND = 1 }

const SHAKE_REDUCED_FACTOR: float = 0.25
## Vertical part of the up vector below which the nose no longer shows the heading. Climbing at full
## bank stays above it.
const LEVEL_LIMIT: float = 0.1

## Node whose interpolated transform is followed (normally an `Aircraft`). Forward = -Z.
@export var target: Node3D
## Band heights used to map the target's height to a follow distance.
@export var band_heights: AltitudeBandsDef
@export_range(55.0, 65.0, 0.5, "suffix:deg") var pitch_deg: float = 60.0
@export_range(5.0, 300.0, 0.5, "suffix:m") var distance_low: float = 38.0
@export_range(5.0, 300.0, 0.5, "suffix:m") var distance_mid: float = 50.0
@export_range(5.0, 300.0, 0.5, "suffix:m") var distance_high: float = 66.0
## BEHIND: angle at which the camera looks down on the aircraft, its own pitch below the horizon and its distance.
@export_range(5.0, 50.0, 0.5, "suffix:deg") var behind_elevation_deg: float = 26.0
@export_range(0.0, 40.0, 0.5, "suffix:deg") var behind_pitch_deg: float = 16.5
@export_range(5.0, 100.0, 0.5, "suffix:m") var behind_distance: float = 24.0
## BEHIND with touch controls: lower and further back, so that the smaller aircraft stands above the status panel.
@export_range(5.0, 50.0, 0.5, "suffix:deg") var behind_touch_elevation_deg: float = 22.0
@export_range(5.0, 100.0, 0.5, "suffix:m") var behind_touch_distance: float = 29.0
## Time to glide from one view to the other.
@export_range(0.05, 3.0, 0.05, "suffix:s") var view_change_time: float = 0.6
## Smoothing time of the yaw spring (time to cover most of a heading change).
@export_range(0.01, 2.0, 0.01, "suffix:s") var yaw_smooth_time: float = 0.35
## Focus point lead along the flight direction at cruise speed, as a share of the follow distance
## (a fixed lead in metres pushed the aircraft off the bottom of the screen in the close LOW view).
@export_range(0.0, 0.5, 0.01) var look_ahead_ratio: float = 0.12
@export_range(0.01, 2.0, 0.01, "suffix:s") var look_ahead_smooth_time: float = 0.4
## Reference speed for look-ahead scaling (m/s); typically the aircraft's cruise speed.
@export_range(1.0, 400.0, 1.0, "suffix:m/s") var reference_speed: float = 80.0
@export_range(0.0, 10.0, 0.05, "suffix:m") var max_shake_offset: float = 1.6
@export_range(0.0, 20.0, 0.1, "suffix:deg") var max_shake_roll: float = 3.0
## Trauma lost per second (trauma is 0..1, offset grows with trauma²).
@export_range(0.1, 10.0, 0.1) var shake_decay: float = 1.6

var yaw: float = 0.0
var trauma: float = 0.0
var view: View = View.ABOVE
## The screen carries touch controls: BEHIND uses its `touch` values.
var has_touch_controls: bool = false
## 0 = ABOVE, 1 = BEHIND, between them while the view changes.
var view_blend: float = 0.0

var _yaw_velocity: float = 0.0
var _look: Vector3 = Vector3.ZERO
var _look_velocity: Vector3 = Vector3.ZERO
var _last_target_pos: Vector3 = Vector3.ZERO
var _shake_time: float = 0.0
var _shake_scale: float = 1.0
var _noise: FastNoiseLite = FastNoiseLite.new()
var _initialized: bool = false

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	# Fixed seed: shake is presentation and must not consume gameplay RNG streams.
	_noise.seed = 7
	_noise.frequency = 0.9
	_apply_shake_setting()
	Settings.settings_changed.connect(_on_settings_changed)


## Adds screen-shake trauma (0..1). Scaled down when the accessibility option is enabled.
func add_shake(amount: float) -> void:
	trauma = clampf(trauma + maxf(amount, 0.0) * _shake_scale, 0.0, 1.0)


## Jumps to the ideal pose without smoothing (scene start, respawn, teleport).
func snap() -> void:
	if target == null:
		return
	var xf: Transform3D = target.get_global_transform_interpolated()
	yaw = FlightModel.heading_of(flat_forward(xf))
	_yaw_velocity = 0.0
	_look = Vector3.ZERO
	_look_velocity = Vector3.ZERO
	_last_target_pos = xf.origin
	_initialized = true
	view_blend = float(view)
	_place(xf.origin, 0.0)


func _process(delta: float) -> void:
	if target == null or delta <= 0.0:
		return
	if not _initialized:
		snap()
		return
	var xf: Transform3D = target.get_global_transform_interpolated()
	var heading: float = FlightModel.heading_of(flat_forward(xf))
	var result: Vector2 = smooth_damp_angle(yaw, heading, _yaw_velocity, yaw_smooth_time, delta)
	yaw = result.x
	_yaw_velocity = result.y
	# Look-ahead from the interpolated ground velocity, so it is as smooth as the position.
	var vel: Vector3 = (xf.origin - _last_target_pos) / delta
	_last_target_pos = xf.origin
	vel.y = 0.0
	var lead: Vector3 = vel / reference_speed * look_ahead_ratio * distance_for_height(xf.origin.y)
	var lead_result: Array[Vector3] = smooth_damp_vec3(_look, lead, _look_velocity, look_ahead_smooth_time, delta)
	_look = lead_result[0]
	_look_velocity = lead_result[1]
	view_blend = move_toward(view_blend, float(view), delta / view_change_time)
	_shake_time += delta
	trauma = maxf(trauma - shake_decay * delta, 0.0)
	_place(xf.origin, delta)


## Changes the view: glides there, or jumps with `at_once`.
func set_view(p_view: View, at_once: bool = false) -> void:
	view = p_view
	if at_once:
		view_blend = float(view)


## Follow distance for a target at `height`: piecewise linear between the band distances, so the
## zoom is continuous during altitude transitions.
func distance_for_height(height: float) -> float:
	if band_heights == null:
		return distance_mid
	var h_low: float = band_heights.low_height
	var h_mid: float = band_heights.mid_height
	var h_high: float = band_heights.high_height
	if height <= h_low:
		return distance_low
	if height <= h_mid:
		return lerpf(distance_low, distance_mid, (height - h_low) / (h_mid - h_low))
	if height <= h_high:
		return lerpf(distance_mid, distance_high, (height - h_mid) / (h_high - h_mid))
	return distance_high


## Critically damped spring toward `target_deg` along the shortest arc. Returns (angle, velocity).
static func smooth_damp_angle(
	current: float, target_deg: float, velocity: float, smooth_time: float, delta: float
) -> Vector2:
	var goal: float = current + wrapf(target_deg - current, -180.0, 180.0)
	return smooth_damp(current, goal, velocity, smooth_time, delta)


## Critically damped spring (exact for constant targets, stable for any delta). Returns (value, velocity).
static func smooth_damp(current: float, goal: float, velocity: float, smooth_time: float, delta: float) -> Vector2:
	var omega: float = 2.0 / maxf(smooth_time, 1e-4)
	var x: float = omega * delta
	var decay: float = 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
	var change: float = current - goal
	var temp: float = (velocity + omega * change) * delta
	var new_velocity: float = (velocity - omega * temp) * decay
	var value: float = goal + (change + temp) * decay
	# Never overshoot the goal (the polynomial approximation can, by a hair, at large delta).
	if (goal - current > 0.0) == (value > goal):
		value = goal
		new_velocity = 0.0
	return Vector2(value, new_velocity)


static func smooth_damp_vec3(
	current: Vector3, goal: Vector3, velocity: Vector3, smooth_time: float, delta: float
) -> Array[Vector3]:
	var rx: Vector2 = smooth_damp(current.x, goal.x, velocity.x, smooth_time, delta)
	var ry: Vector2 = smooth_damp(current.y, goal.y, velocity.y, smooth_time, delta)
	var rz: Vector2 = smooth_damp(current.z, goal.z, velocity.z, smooth_time, delta)
	return [Vector3(rx.x, ry.x, rz.x), Vector3(rx.y, ry.y, rz.y)]


func _place(target_pos: Vector3, _delta: float) -> void:
	var share: float = smoothstep(0.0, 1.0, view_blend)
	var focus: Vector3 = target_pos + _look * (1.0 - share)
	var behind: float = behind_touch_distance if has_touch_controls else behind_distance
	var elevation: float = behind_touch_elevation_deg if has_touch_controls else behind_elevation_deg
	var distance: float = lerpf(distance_for_height(target_pos.y), behind, share)
	var yaw_rad: float = deg_to_rad(yaw)
	var pitch_rad: float = deg_to_rad(lerpf(pitch_deg, elevation, share))
	var forward_flat: Vector3 = Vector3(sin(yaw_rad), 0.0, -cos(yaw_rad))
	var offset: Vector3 = -forward_flat * cos(pitch_rad) * distance + Vector3.UP * sin(pitch_rad) * distance
	global_position = focus + offset
	rotation = Vector3(-deg_to_rad(lerpf(pitch_deg, behind_pitch_deg, share)), -yaw_rad, 0.0)
	_apply_shake_offset()


func _apply_shake_offset() -> void:
	var strength: float = trauma * trauma
	if strength <= 0.0:
		camera.position = Vector3.ZERO
		camera.rotation = Vector3.ZERO
		return
	var t: float = _shake_time * 60.0
	camera.position = (
		Vector3(_noise.get_noise_2d(t, 0.0), _noise.get_noise_2d(0.0, t), 0.0) * max_shake_offset * strength
	)
	camera.rotation = Vector3(0.0, 0.0, deg_to_rad(max_shake_roll * strength * _noise.get_noise_2d(t, t)))


## Direction of the flight path on the ground plane (x, z), also while the aircraft flies a loop.
static func flat_forward(xf: Transform3D) -> Vector2:
	var f: Vector3 = -xf.basis.z
	var up: Vector3 = xf.basis.y
	if up.y > LEVEL_LIMIT:
		return Vector2(f.x, f.z)
	# Nose near the vertical or inverted (loop, no bank): nose and up vector together keep the heading.
	return Vector2(f.x, f.z) * up.y - Vector2(up.x, up.z) * f.y


func _apply_shake_setting() -> void:
	var reduced: bool = Settings.get_value(&"accessibility", &"reduce_shake")
	_shake_scale = SHAKE_REDUCED_FACTOR if reduced else 1.0


func _on_settings_changed(section: StringName, key: StringName, _value: Variant) -> void:
	if section == &"accessibility" and key == &"reduce_shake":
		_apply_shake_setting()
