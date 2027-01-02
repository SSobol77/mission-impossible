# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Hands of the player on the camera (M8-91, docs/06-controls-ux.md): held keys bring the target closer, turn the view
## around the aircraft, or give the mouse to the view. Everything springs back when it is let go. The aircraft never
## feels any of it. Only in the slim version on computers.
class_name CameraHands
extends Node

## Degrees per unit of mouse travel, and the furthest way up and down.
const MOUSE_DEG: float = 0.25
const PITCH_MAX: float = 70.0
## Angle up of the key LOOK_UP.
const UP_DEG: float = 50.0

## Returns the camera of the flight, or null.
var rig: Callable

var _is_looking: bool = false
var _by_mouse: Vector2 = Vector2.ZERO
var _mode_before: Input.MouseMode = Input.MOUSE_MODE_VISIBLE


func _init(p_rig: Callable) -> void:
	rig = p_rig
	name = "CameraHands"
	process_mode = Node.PROCESS_MODE_ALWAYS


func _exit_tree() -> void:
	if _is_looking:
		_is_looking = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var camera: CameraRig = rig.call()
	if camera != null:
		camera.release()


## The mouse turns the view now instead of flying the aircraft.
static func has_mouse() -> bool:
	return SlimBuild.has_new_flight() and Input.is_action_pressed(InputActions.LOOK)


func _process(_delta: float) -> void:
	var camera: CameraRig = rig.call()
	if camera == null:
		return
	var is_flying: bool = not GameClock.is_paused()
	_take_mouse(is_flying and has_mouse())
	camera.is_zoomed = is_flying and Input.is_action_pressed(InputActions.ZOOM)
	camera.look = by_keys() + _by_mouse if is_flying else Vector2.ZERO


func _input(event: InputEvent) -> void:
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if not _is_looking or motion == null:
		return
	_by_mouse.x = wrapf(_by_mouse.x + motion.relative.x * MOUSE_DEG, -180.0, 180.0)
	_by_mouse.y = clampf(_by_mouse.y - motion.relative.y * MOUSE_DEG, -PITCH_MAX, PITCH_MAX)


## Turn of the view that the look keys ask for: degrees to the right and up. Back and a side together look back over
## that shoulder.
static func by_keys() -> Vector2:
	var side: float = Input.get_axis(InputActions.LOOK_LEFT, InputActions.LOOK_RIGHT)
	var back: bool = Input.is_action_pressed(InputActions.LOOK_BACK)
	var up: float = UP_DEG if Input.is_action_pressed(InputActions.LOOK_UP) else 0.0
	if back:
		return Vector2(180.0 if is_zero_approx(side) else signf(side) * 135.0, up)
	return Vector2(side * 90.0, up)


func _take_mouse(wanted: bool) -> void:
	if wanted == _is_looking:
		return
	_is_looking = wanted
	_by_mouse = Vector2.ZERO
	if wanted:
		_mode_before = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if GameClock.is_paused() else _mode_before
