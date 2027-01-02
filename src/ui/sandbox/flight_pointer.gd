# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Mouse pointer of a flight on a computer (M8-24): hands the mouse to the player's `MouseStick`, keeps the pointer in
## the window while the aircraft is flown, and draws it as a ring with a line from the middle of the screen. In every
## menu, and while the game is paused, the normal pointer comes back. A mouse with a spring (`MouseStick.springs`, slim
## version) is held by the window: only its movement counts, and the ring shows the stick.
class_name FlightPointer
extends Control

const RING: float = 15.0
const COLOR: Color = Color(0.45, 0.88, 1.0, 0.85)
const LINE: Color = Color(0.45, 0.88, 1.0, 0.22)
## Part of the way from the middle that stays free, so that the line does not cross the gunsight.
const LINE_FROM: float = 0.35

## Returns the input source that flies the player's aircraft now.
var source: Callable
## False while a page covers a flight that goes on (duels).
var is_flying: bool = true

var _held: bool = false
## The mouse turns the camera for a while (`CameraHands`).
var _is_lent: bool = false


func _init(p_source: Callable) -> void:
	source = p_source
	name = "FlightPointer"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _exit_tree() -> void:
	_hold(false)


## The mouse stick of the player's source; null when something else flies the aircraft (touch, replay, autopilot).
func stick() -> MouseStick:
	var device: DeviceInputSource = _device()
	return device.mouse if device != null and device.mouse.enabled else null


func _device() -> DeviceInputSource:
	var flown: InputSource = source.call()
	return flown as DeviceInputSource


func _process(_delta: float) -> void:
	_hold(is_flying and not GameClock.is_paused() and stick() != null)
	if _held:
		_lend(CameraHands.has_mouse())
		queue_redraw()


func _input(event: InputEvent) -> void:
	if not _held:
		return
	var mouse: MouseStick = stick()
	if mouse == null:
		return
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null and not _is_lent and mouse.springs:
		mouse.move(motion.relative, get_viewport_rect().size)
	elif event is InputEventMouse and not _is_lent:
		mouse.point((event as InputEventMouse).position, get_viewport_rect().size)
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null and button.pressed:
		if button.button_index == MOUSE_BUTTON_WHEEL_UP:
			_device().lever.nudge(1)
		elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_device().lever.nudge(-1)


## The stick is in the middle while the camera has the mouse, and the pointer comes back there.
func _lend(wanted: bool) -> void:
	if wanted == _is_lent:
		return
	_is_lent = wanted
	_centre()


func _centre() -> void:
	var middle: Vector2 = get_viewport_rect().size * 0.5
	var mouse: MouseStick = stick()
	if mouse != null:
		mouse.is_active = false
		mouse.point(middle, get_viewport_rect().size)
		mouse.rest()
	if mouse == null or not mouse.springs:
		get_viewport().warp_mouse(middle)


## Takes the pointer for the flight or gives it back. The flight begins with the pointer in the middle.
func _hold(wanted: bool) -> void:
	if wanted == _held:
		return
	_held = wanted
	queue_redraw()
	var mouse: MouseStick = stick()
	var held: Input.MouseMode = Input.MOUSE_MODE_CONFINED_HIDDEN
	if mouse != null and mouse.springs:
		held = Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = held if wanted else Input.MOUSE_MODE_VISIBLE
	if mouse != null:
		mouse.is_active = false
	if wanted:
		_is_lent = false
		_centre()


func _draw() -> void:
	var mouse: MouseStick = stick() if _held else null
	if mouse == null or not mouse.is_active:
		return
	var middle: Vector2 = size * 0.5
	var at: Vector2 = middle + mouse.offset * size.y
	draw_line(middle.lerp(at, LINE_FROM), at, LINE, 2.0, true)
	draw_arc(at, RING, 0.0, TAU, 32, COLOR, 2.5, true)
	draw_circle(at, 2.5, COLOR, true, -1.0, true)
