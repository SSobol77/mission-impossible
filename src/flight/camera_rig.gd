# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Camera of a flight (GDD §3, docs/backlog M1-06) with three views: ABOVE, oblique with the ground filling the screen,
## BEHIND (M8-21), low behind the tail with the horizon in view, and PILOT (M8-90), just above the cockpit. Switching
## glides from one to the other.
##
## BEHIND follows the flight path in climbs, dives, loops and rolls (M8-78): its horizon is carried along over the top
## of a loop and turns level again when the aircraft flies upright. ABOVE keeps a fixed pitch, with the yaw following
## the target heading through a critically damped spring, distance by altitude (closer at LOW), look-ahead in the
## flight direction and trauma-based screen shake.
##
## PILOT is bolted to the airframe (`AirframeDef.pilot_view`) and looks along its nose without any lag: the horizon
## banks, a loop turns the world around. A lost aircraft is seen from behind.
##
## Presentation only: runs in `_process`, reads the target's *interpolated* transform so it is
## smooth at any render rate with the 60 Hz physics tick, and never mutates gameplay state.
## The rig's own physics interpolation is off because it is moved every rendered frame.
class_name CameraRig
extends Node3D

enum View { ABOVE = 0, BEHIND = 1, PILOT = 2 }

## Shake while the flow separates from the wing (M8-83).
const BUFFET_TRAUMA: float = 0.4
## A surge of the engine (M8-88): way the camera falls back (m), widening of the picture (degrees) for a push of one
## weight, and the shake when an engine catches.
const SURGE_WAY: float = 16.0
const SURGE_FOV: float = 22.0
const CATCH_TRAUMA: float = 0.55
const SHAKE_REDUCED_FACTOR: float = 0.25
## Smoothing time of the direction and rate (1/s) at which the picture levels, in the view from behind.
const FOLLOW_S: float = 0.14
const LEVEL_RATE: float = 3.5
## Lean of the picture into a turn at a bank of 90 degrees.
const LEAN_DEG: float = 14.0
const GROUND_GAP: float = 1.5
## BEHIND in the slim version on computers (M8-91), measured on the owner's pictures of 2026-12-30: the camera looks
## along the flight path. The horizon stays level, so a bank shows on the aircraft.
const CHASE_SPANS: float = 1.8
const CHASE_ELEVATION_DEG: float = 11.5
const CHASE_PITCH_DEG: float = 1.5
const CHASE_FOLLOW_S: float = 0.25
## The same two angles on a path that climbs or dives (M8-106, M8-107): the camera sinks and looks up, so that the sky
## above the aircraft fills the picture, or rises and looks down on the land below it. The flight path itself, where the
## guns point, stays below the compass and above the panels. SLOPES: slope of the path (degrees) without and with all of
## it.
const CLIMB_ANGLES: Vector2 = Vector2(4.5, -12.0)
const DIVE_ANGLES: Vector2 = Vector2(12.5, 14.0)
const SLOPES: Vector2 = Vector2(2.0, 20.0)
const SLOPE_S: float = 0.3
const SPAN_LEAST: float = 8.0
## With bombs armed (M8-110) the picture looks further down until the whole blast of a bomb released now lies in it: its
## near edge stands at this share of the way from the middle of the picture to the lower edge. At most so many degrees,
## with the camera rising by a share of them, and the time to get there. A climb keeps its own picture.
const BOMB_EDGE: float = 0.94
const BOMB_TILT_MOST: float = 30.0
const BOMB_RISE: float = 0.4
const BOMB_S: float = 0.45
## In a roll the nose circles around the flight path (M8-94). The picture then looks along the path, so that the
## aircraft turns in front of a steady horizon: roll rate (deg/s) from which that begins and at which it does so
## entirely, time to get there and the way back to the nose (s).
const STEADY_ROLL: Vector2 = Vector2(35.0, 90.0)
const STEADY_IN_S: float = 0.12
const STEADY_OUT_S: float = 0.9
## Narrow picture for aiming: share of the usual angle (18 of 50 degrees) and how fast it closes.
const ZOOM_SHARE: float = 0.36
const ZOOM_S: float = 0.08
const LOOK_S: float = 0.1
## PILOT: wider picture (degrees), share of the shake of the far views, and the way (m) that a surge of the engine
## presses the head back.
const PILOT_FOV: float = 10.0
const PILOT_SHAKE: float = 0.08
const PILOT_SURGE_WAY: float = 0.5
## Share of the usual size of the aircraft's own muzzle flash in the PILOT view.
const PILOT_FLASH: float = 0.2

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
## 1 = PILOT, 0 = one of the views from outside.
var pilot_blend: float = 0.0

## Held by `CameraHands` (M8-91): the picture is narrow, and the view is turned by degrees to the right (x) and up (y).
var is_zoomed: bool = false
var look: Vector2 = Vector2.ZERO
## Place on the ground that has to stay in the picture behind the aircraft (set by the bomb sight), INF = none.
var bomb_point: Vector3 = Vector3.INF

## The same as they are now: 0 .. 1, and degrees.
var _zoom: float = 0.0
var _turned: Vector2 = Vector2.ZERO
## Width of the model on the screen and the model it was measured on.
var _drawn_span: float = 0.0
var _measured: Node3D
## Flight path (-Z) and the "up" of the picture carried along with it, without lag.
var _path: Basis = Basis.IDENTITY
## The same with the lag and the lean of the camera behind the aircraft.
var _frame: Basis = Basis.IDENTITY
## Share of the flight path in the direction of the picture, 0 = along the nose.
var _steady: float = 0.0
## 1 = the picture of a climb, -1 = of a dive.
var _slope: float = 0.0
## Degrees that the picture looks further down for the bombs.
var _bomb_tilt: float = 0.0
var _yaw_velocity: float = 0.0
var _look: Vector3 = Vector3.ZERO
var _look_velocity: Vector3 = Vector3.ZERO
var _last_target_pos: Vector3 = Vector3.ZERO
var _shake_time: float = 0.0
var _shake_scale: float = 1.0
var _noise: FastNoiseLite = FastNoiseLite.new()
var _initialized: bool = false
var _feel: EngineFeel = EngineFeel.new()
var _usual_fov: float = 0.0

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_usual_fov = camera.fov
	# Fixed seed: shake is presentation and must not consume gameplay RNG streams.
	_noise.seed = 7
	_noise.frequency = 0.9
	_apply_shake_setting()
	Settings.settings_changed.connect(_on_settings_changed)


## Adds screen-shake trauma (0..1). Scaled down when the accessibility option is enabled.
func add_shake(amount: float) -> void:
	trauma = clampf(trauma + maxf(amount, 0.0) * _shake_scale, 0.0, 1.0)


## Shake of an airframe close to and in the stall (M8-83).
func _buffet() -> float:
	var aircraft: Aircraft = target as Aircraft
	if aircraft == null or aircraft.is_destroyed() or aircraft.flight.airframe == null:
		return 0.0
	return aircraft.flight.airframe.buffet() * BUFFET_TRAUMA * _shake_scale


## Follows how the engine pushes the aircraft forward, and shakes the camera when the engine catches.
func _feel_engine(delta: float) -> void:
	var aircraft: Aircraft = target as Aircraft
	if aircraft == null or aircraft.is_destroyed() or aircraft.flight.airframe == null:
		return
	var plant: PowerPlant = aircraft.flight.airframe.power_plant()
	if plant == null:
		return
	_feel.update(plant, plant.weight(), delta)
	if _feel.has_caught:
		add_shake(CATCH_TRAUMA)


## Jumps to the ideal pose without smoothing (scene start, respawn, teleport).
## Far plane, for maps whose land goes on behind the usual one (`WideLand`).
func set_view_distance(metres: float) -> void:
	camera.far = metres


func snap() -> void:
	if target == null:
		return
	var xf: Transform3D = target.get_global_transform_interpolated()
	_path = upright(-xf.basis.z, Vector3.UP, _path)
	_frame = _path
	_steady = 0.0
	yaw = heading_now()
	_yaw_velocity = 0.0
	_look = Vector3.ZERO
	_look_velocity = Vector3.ZERO
	_feel.reset()
	_zoom = 0.0
	_turned = Vector2.ZERO
	_bomb_tilt = 0.0
	_last_target_pos = xf.origin
	_initialized = true
	_jump_to_view()
	_place(xf)


func _process(delta: float) -> void:
	if target == null or delta <= 0.0:
		return
	if not _initialized:
		snap()
		return
	var xf: Transform3D = target.get_global_transform_interpolated()
	_follow_path(xf.basis, delta)
	var heading: float = heading_now()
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
	view_blend = move_toward(view_blend, _wanted_blend(), delta / view_change_time)
	pilot_blend = move_toward(pilot_blend, _wanted_pilot(), delta / view_change_time)
	_zoom = lerpf(_zoom, 1.0 if is_zoomed else 0.0, 1.0 - exp(-delta / ZOOM_S))
	_turned = _turned.lerp(look, 1.0 - exp(-delta / LOOK_S))
	_slope = lerpf(_slope, slope_share(-_path.z, _path.y), 1.0 - exp(-delta / SLOPE_S))
	_bomb_tilt = lerpf(_bomb_tilt, _wanted_bomb_tilt(), 1.0 - exp(-delta / BOMB_S))
	_shake_time += delta
	_feel_engine(delta)
	trauma = maxf(trauma - shake_decay * delta, _buffet())
	_place(xf)
	_fit_flash()


## Changes the view: glides there, or jumps with `at_once`.
func set_view(p_view: View, at_once: bool = false) -> void:
	view = p_view
	if at_once:
		_jump_to_view()


## Nobody holds the camera any more.
func release() -> void:
	is_zoomed = false
	look = Vector2.ZERO


func _jump_to_view() -> void:
	view_blend = _wanted_blend()
	pilot_blend = _wanted_pilot()


func _wanted_blend() -> float:
	return 0.0 if view == View.ABOVE else 1.0


## Nobody looks out of an aircraft that is lost, or that has no known cockpit.
func _wanted_pilot() -> float:
	var aircraft: Aircraft = target as Aircraft
	if view != View.PILOT or aircraft == null or aircraft.is_destroyed():
		return 0.0
	return 1.0 if _shown_airframe(aircraft) != null else 0.0


## Airframe of the model on the screen: a Red campaign shows other aircraft than the definition names.
static func _shown_airframe(aircraft: Aircraft) -> AirframeDef:
	return HomeSide.look(aircraft.definition).airframe


func _fit_flash() -> void:
	var aircraft: Aircraft = target as Aircraft
	if aircraft != null:
		aircraft.set_flash_share(PILOT_FLASH if pilot_blend > 0.5 else 1.0)


## Place and direction of the PILOT view for an aircraft drawn at `body`.
func _pilot_pose(body: Transform3D) -> Transform3D:
	var eye: Vector3 = _shown_airframe(target as Aircraft).pilot_view
	eye.z += _feel.surge * PILOT_SURGE_WAY * _shake_scale
	return Transform3D(body.basis.orthonormalized() * _look_turn(), body * eye)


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


func _place(body: Transform3D) -> void:
	var target_pos: Vector3 = body.origin
	var share: float = smoothstep(0.0, 1.0, view_blend)
	var focus: Vector3 = target_pos + _look * (1.0 - share)
	var behind: float = behind_touch_distance if has_touch_controls else behind_distance
	var elevation: float = behind_touch_elevation_deg if has_touch_controls else behind_elevation_deg
	var tilt: float = behind_pitch_deg
	if _chases():
		behind = _chase_distance()
		var angles: Vector2 = _chase_angles()
		elevation = angles.x
		tilt = angles.y * (1.0 - _zoom)
	behind += _feel.surge * SURGE_WAY * _shake_scale * behind / behind_distance
	var distance: float = distance_for_height(target_pos.y)
	var yaw_rad: float = deg_to_rad(yaw)
	var pitch_rad: float = deg_to_rad(pitch_deg)
	var forward_flat: Vector3 = Vector3(sin(yaw_rad), 0.0, -cos(yaw_rad))
	var offset: Vector3 = -forward_flat * cos(pitch_rad) * distance + Vector3.UP * sin(pitch_rad) * distance
	var above: Basis = Basis.from_euler(Vector3(-deg_to_rad(pitch_deg), -yaw_rad, 0.0))
	if share > 0.0:
		var low: float = deg_to_rad(elevation)
		var frame: Basis = _frame * _look_turn()
		offset = offset.lerp(frame * Vector3(0.0, sin(low), cos(low)) * behind, share)
		above = above.slerp(_with_horizon(frame * Basis(Vector3.RIGHT, -deg_to_rad(tilt))), share)
	var pose: Transform3D = Transform3D(above, _over_ground(focus + offset))
	var inside: float = smoothstep(0.0, 1.0, pilot_blend)
	if inside > 0.0:
		var pilot: Transform3D = _pilot_pose(body)
		pose = Transform3D(pose.basis.slerp(pilot.basis, inside), pose.origin.lerp(pilot.origin, inside))
	global_transform = pose
	var angle: float = _usual_fov + _feel.surge * SURGE_FOV * _shake_scale + PILOT_FOV * inside
	camera.fov = angle * _narrowing()
	_apply_shake_offset()


## The view from behind is the one of the owner's pictures.
func _chases() -> bool:
	return not has_touch_controls and SlimBuild.has_new_flight()


## How much further down than usual the picture has to look to show `bomb_point`, measured from where the camera is.
func _wanted_bomb_tilt() -> float:
	if view != View.BEHIND or not _chases() or not bomb_point.is_finite():
		return 0.0
	var to_point: Vector3 = (bomb_point - global_position) * _frame
	var down: float = rad_to_deg(atan2(-to_point.y, maxf(-to_point.z, 0.0)))
	var shown: float = rad_to_deg(atan(BOMB_EDGE * tan(deg_to_rad(_usual_fov * 0.5)))) + _path_angles().y
	var is_upright: float = smoothstep(0.5, 0.9, _path.y.y)
	return clampf(down - shown, 0.0, BOMB_TILT_MOST) * (1.0 - maxf(_slope, 0.0)) * is_upright


func _chase_angles() -> Vector2:
	var bombs: float = _bomb_tilt * (1.0 - _zoom) * maxf(cos(deg_to_rad(_turned.x)), 0.0)
	return _path_angles() + Vector2(BOMB_RISE, 1.0) * bombs


## Angle of the camera above the flight path and angle of the picture below it. Nothing of the climb or the dive is left
## while the pilot aims or looks around.
func _path_angles() -> Vector2:
	var share: float = _slope * (1.0 - _zoom) * maxf(cos(deg_to_rad(_turned.x)), 0.0)
	var level: Vector2 = Vector2(CHASE_ELEVATION_DEG, CHASE_PITCH_DEG)
	return level.lerp(CLIMB_ANGLES if share > 0.0 else DIVE_ANGLES, absf(share))


## How much a path along `ahead` counts as a climb (to 1) or a dive (to -1). Over the top of a loop, where the picture
## with `up` at its top stands on its head, it counts as neither.
static func slope_share(ahead: Vector3, up: Vector3) -> float:
	var slope: float = rad_to_deg(asin(clampf(ahead.y, -1.0, 1.0)))
	return signf(slope) * smoothstep(SLOPES.x, SLOPES.y, absf(slope)) * smoothstep(-0.5, 0.5, up.y)


func _narrowing() -> float:
	return lerpf(1.0, ZOOM_SHARE, _zoom)


## Turn of the view around the aircraft, or of the pilot's head.
func _look_turn() -> Basis:
	return Basis(Vector3.UP, -deg_to_rad(_turned.x)) * Basis(Vector3.RIGHT, deg_to_rad(_turned.y))


## A look to the side of a climbing aircraft keeps the horizon level, unless the picture is on its head.
func _with_horizon(sight: Basis) -> Basis:
	var share: float = absf(sin(deg_to_rad(_turned.x))) * smoothstep(0.2, 0.7, sight.y.y)
	return upright(-sight.z, sight.y.lerp(Vector3.UP, share), sight) if share > 0.0 else sight


## The same picture for a small and a large aircraft. The model counts: some are drawn smaller than their airframe.
func _chase_distance() -> float:
	var aircraft: Aircraft = target as Aircraft
	if aircraft == null or aircraft.visual == null:
		return behind_distance
	if _measured != aircraft.visual.model:
		_measured = aircraft.visual.model
		_drawn_span = AircraftVisual.span_of(_measured)
	return CHASE_SPANS * maxf(_drawn_span, SPAN_LEAST)


func _apply_shake_offset() -> void:
	var strength: float = trauma * trauma * lerpf(1.0, PILOT_SHAKE, pilot_blend) * _narrowing()
	if strength <= 0.0:
		camera.position = Vector3.ZERO
		camera.rotation = Vector3.ZERO
		return
	var t: float = _shake_time * 60.0
	camera.position = (
		Vector3(_noise.get_noise_2d(t, 0.0), _noise.get_noise_2d(0.0, t), 0.0) * max_shake_offset * strength
	)
	camera.rotation = Vector3(0.0, 0.0, deg_to_rad(max_shake_roll * strength * _noise.get_noise_2d(t, t)))


## Carries the "up" of the picture along the path of the aircraft `body` and levels it while the aircraft is upright.
func _follow_path(body: Basis, delta: float) -> void:
	var ahead: Vector3 = _sight(-body.z.normalized(), delta)
	var before: Vector3 = -_path.z
	var up: Vector3 = _path.y
	if before.dot(ahead) > -0.999:
		up = Quaternion(before, ahead) * up
	var level: Vector3 = Vector3.UP - ahead * ahead.y
	# Upside down over a loop the picture stays with the pilot; it turns level when the aircraft does.
	if level.length_squared() > 0.01 and (up.y > 0.0 or body.y.y > 0.0):
		var angle: float = up.signed_angle_to(level.normalized(), ahead)
		up = up.rotated(ahead, angle * (1.0 - exp(-LEVEL_RATE * level.length() * delta)))
	_path = upright(ahead, up, _path)
	var lean: float = 0.0 if _chases() else deg_to_rad(LEAN_DEG) * body.x.dot(-_path.y)
	var wanted: Basis = _path.rotated(ahead, lean)
	_frame = _frame.slerp(wanted, 1.0 - exp(-delta / (CHASE_FOLLOW_S if _chases() else FOLLOW_S))).orthonormalized()


## Direction of the picture: along the `nose`, in a roll along the flight path.
func _sight(nose: Vector3, delta: float) -> Vector3:
	var aircraft: Aircraft = target as Aircraft
	if not _chases() or aircraft == null or aircraft.flight == null or aircraft.flight.airframe == null:
		return nose
	var flight: FlightModel = aircraft.flight
	var wanted: float = smoothstep(STEADY_ROLL.x, STEADY_ROLL.y, absf(flight.airframe.roll_rate))
	var time: float = STEADY_IN_S if wanted > _steady else STEADY_OUT_S
	_steady = lerpf(_steady, wanted, 1.0 - exp(-delta / time))
	var path: Vector3 = flight.airframe.air_over_ground(flight) + Vector3.UP * flight.vertical_speed
	# Far apart the aircraft tumbles: there is no path to look along.
	if path.length() < 5.0 or path.normalized().dot(nose) < 0.7:
		return nose
	return nose.slerp(path.normalized(), _steady).normalized()


## Heading (degrees) of the picture. Over the top of a loop it stays the heading of the entry.
func heading_now() -> float:
	var ahead: Vector3 = -_path.z
	var up: Vector3 = _path.y
	var flat: Vector2 = Vector2(ahead.x, ahead.z) * up.y - Vector2(up.x, up.z) * ahead.y
	return FlightModel.heading_of(flat) if flat.length_squared() > 1e-6 else yaw


## Axes of a picture that looks along `ahead` with `up` at the top; `fallback` when they are parallel.
static func upright(ahead: Vector3, up: Vector3, fallback: Basis) -> Basis:
	var right: Vector3 = ahead.cross(up)
	if right.length_squared() < 1e-6:
		return fallback
	right = right.normalized()
	return Basis(right, right.cross(ahead).normalized(), -ahead.normalized())


## Keeps the camera above the ground when the aircraft pulls up from low height.
func _over_ground(at: Vector3) -> Vector3:
	var aircraft: Aircraft = target as Aircraft
	if aircraft != null and aircraft.flight != null:
		at.y = maxf(at.y, aircraft.flight.surface_at(at.x, at.z) - FlightModel.BELLY + GROUND_GAP)
	return at


func _apply_shake_setting() -> void:
	var reduced: bool = Settings.get_value(&"accessibility", &"reduce_shake")
	_shake_scale = SHAKE_REDUCED_FACTOR if reduced else 1.0


func _on_settings_changed(section: StringName, key: StringName, _value: Variant) -> void:
	if section == &"accessibility" and key == &"reduce_shake":
		_apply_shake_setting()
