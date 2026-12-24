# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Measures on-screen jitter of the aircraft seen through the CameraRig (M1-06 acceptance).
##
## Run with a fixed render rate; physics stays at 60 Hz, so 30/60/120 fps give 2/1/0.5 physics
## ticks per frame:
##   godot --headless --path . --fixed-fps 120 res://tools/probe_camera_jitter.tscn
## (a scene rather than `-s`, so project autoloads such as `Settings` exist).
## Metric: on-screen position of the aircraft (pixels at 1080p with the rig's FOV), compared per
## frame with the value predicted from its neighbours by a cubic stencil
## (-p[i-2] + 4p[i-1] + 4p[i+1] - p[i+2]) / 6. Genuine smooth motion (turns, zoom, spring lag)
## cancels out; a frame showing a stale or non-interpolated transform does not. Prints the worst
## residual for the interpolated transform (what the game renders) and for the raw physics
## transform as a sensitivity baseline. Exit code 1 if the interpolated residual > threshold.
extends Node

const FRAMES: int = 600
const WARMUP: int = 60
## Genuine motion sampled at 30 fps (zoom and lead change during band transitions) already leaves
## ~1.4 px in this stencil, identical for the raw transform; a stale transform shows up as 20-40 px.
const THRESHOLD_PX: float = 2.0
const SCREEN_HEIGHT_PX: float = 1080.0

var _aircraft: Aircraft
var _rig: CameraRig
var _frame: int = 0
var _interp: Array[Vector3] = []
var _raw: Array[Vector3] = []


func _ready() -> void:
	_aircraft = (load("res://src/flight/aircraft.tscn") as PackedScene).instantiate()
	add_child(_aircraft)
	var intents: Array[ControlIntent] = []
	for i: int in 60 * 20:
		var c: ControlIntent = ControlIntent.new()
		# Continuous stick movement (left/right weaving up to 90 % and throttle changes) exercises the
		# yaw spring, zoom and look-ahead; a stepped input would add genuine, non-jitter kinks.
		var t: float = i / 60.0
		c.steer = Vector2(0.9 * sin(t * 0.9), 0.6 * sin(t * 0.37))
		if i == 300:
			c.altitude_request = -1
		elif i == 700:
			c.altitude_request = 1
		intents.append(c)
	_aircraft.input_source = ReplayInputSource.new(intents)
	_rig = (load("res://src/flight/camera_rig.tscn") as PackedScene).instantiate()
	_rig.target = _aircraft
	add_child(_rig)


func _process(delta: float) -> void:
	_frame += 1
	if _frame > WARMUP:
		var cam_inv: Transform3D = _rig.camera.global_transform.affine_inverse()
		_interp.append(cam_inv * _aircraft.get_global_transform_interpolated().origin)
		_raw.append(cam_inv * _aircraft.global_transform.origin)
	if _frame >= WARMUP + FRAMES:
		var fps: int = roundi(1.0 / maxf(delta, 1e-6))
		var jitter: float = _max_residual_px(_interp)
		var baseline: float = _max_residual_px(_raw)
		print(
			(
				"camera jitter: render %s fps, physics %d Hz: interpolated %.3f px, raw physics %.3f px -> %s"
				% [fps, Engine.physics_ticks_per_second, jitter, baseline, "OK" if jitter <= THRESHOLD_PX else "JITTER"]
			)
		)
		get_tree().quit(0 if jitter <= THRESHOLD_PX else 1)


func _max_residual_px(points: Array[Vector3]) -> float:
	var focal: float = (SCREEN_HEIGHT_PX * 0.5) / tan(deg_to_rad(_rig.camera.fov) * 0.5)
	var screen: Array[Vector2] = []
	for p: Vector3 in points:
		# Camera looks down -Z; perspective divide by the depth.
		screen.append(Vector2(p.x, p.y) * focal / maxf(-p.z, 0.01))
	var worst: float = 0.0
	for i: int in range(2, screen.size() - 2):
		var predicted: Vector2 = (-screen[i - 2] + 4.0 * screen[i - 1] + 4.0 * screen[i + 1] - screen[i + 2]) / 6.0
		worst = maxf(worst, screen[i].distance_to(predicted))
	return worst
