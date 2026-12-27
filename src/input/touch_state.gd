# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Multi-touch state machine of the on-screen controls (radar-anchored stick, buttons, throttle lever).
##
## Fed with InputEventScreenTouch / InputEventScreenDrag by the UI layer (TouchControls), read
## once per physics tick by TouchInputSource. Each finger (event index) is bound at touch-down to
## at most one control and keeps it until release, so stick + fire + throttle with three fingers
## work independently. The stick stays centered in the radar; its vector is the finger offset
## divided by the stick travel, length <= 1. The throttle lever keeps its notch after release.
class_name TouchState
extends RefCounted

## Emitted on touch-down of a button (pause is acted on immediately by the UI).
signal button_pressed(button: TouchLayout.TouchButton)

const NO_FINGER: int = -1

var layout: TouchLayout
## Fixed stick/radar center (viewport px).
var stick_origin: Vector2 = Vector2.ZERO
var stick_finger: int = NO_FINGER
## Raw stick vector in screen orientation (x right, y down), length <= 1.
var stick_vector: Vector2 = Vector2.ZERO
var lever_finger: int = NO_FINGER
## Notch of the throttle lever: +1 fast, 0 cruise, -1 slow.
var throttle: int = 0

## Finger index -> TouchLayout.TouchButton.
var _finger_buttons: Dictionary[int, int] = {}
## Buttons touched since they were last read (`take_press`), also when the finger has already left.
var _touched: Dictionary[int, bool] = {}


func _init(touch_layout: TouchLayout) -> void:
	layout = touch_layout


## Replaces the layout (resize, settings change); releases everything to avoid stuck controls.
func set_layout(touch_layout: TouchLayout) -> void:
	layout = touch_layout
	release_all()


## Processes one event. Returns true if the event was used by the controls.
func handle_event(event: InputEvent) -> bool:
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		return _on_touch(touch.index, touch.position, touch.pressed)
	if event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event
		return _on_drag(drag.index, drag.position)
	return false


func is_pressed(button: TouchLayout.TouchButton) -> bool:
	return _finger_buttons.values().has(button)


## Reads `button` for one physics tick: held now, or tapped since the last read. A tap that begins and ends between
## two ticks still counts as one press.
func take_press(button: TouchLayout.TouchButton) -> bool:
	return _touched.erase(button) or is_pressed(button)


func is_stick_active() -> bool:
	return stick_finger != NO_FINGER


func active_fingers() -> int:
	return _finger_buttons.size() + int(is_stick_active()) + int(lever_finger != NO_FINGER)


## Releases every finger (app paused, focus lost, layout change). The lever stays where it was set.
func release_all() -> void:
	_finger_buttons.clear()
	_touched.clear()
	stick_finger = NO_FINGER
	stick_vector = Vector2.ZERO
	lever_finger = NO_FINGER


func _on_touch(index: int, position: Vector2, pressed: bool) -> bool:
	if not pressed:
		return _on_release(index)
	var button: int = layout.button_at(position)
	if button >= 0:
		_finger_buttons[index] = button
		_touched[button] = true
		button_pressed.emit(button)
		return true
	if stick_finger == NO_FINGER and layout.in_stick_zone(position):
		stick_finger = index
		stick_origin = layout.stick_center
		_update_stick(position)
		return true
	if lever_finger == NO_FINGER and layout.on_lever(position):
		lever_finger = index
		throttle = layout.lever_notch(position.y)
		return true
	return false


func _on_release(index: int) -> bool:
	if index == stick_finger:
		stick_finger = NO_FINGER
		stick_vector = Vector2.ZERO
		return true
	if index == lever_finger:
		lever_finger = NO_FINGER
		return true
	return _finger_buttons.erase(index)


func _on_drag(index: int, position: Vector2) -> bool:
	if index == lever_finger:
		throttle = layout.lever_notch(position.y)
		return true
	if index == stick_finger:
		_update_stick(position)
		return true
	return _finger_buttons.has(index)


func _update_stick(position: Vector2) -> void:
	var offset: Vector2 = (position - stick_origin) / maxf(layout.stick_travel, 1.0)
	stick_vector = offset.limit_length(1.0)
