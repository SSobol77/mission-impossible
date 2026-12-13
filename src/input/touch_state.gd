# SPDX-License-Identifier: GPL-2.0-only
## Multi-touch state machine of the on-screen controls (floating stick + buttons).
##
## Fed with InputEventScreenTouch / InputEventScreenDrag by the UI layer (TouchControls), read
## once per physics tick by TouchInputSource. Each finger (event index) is bound at touch-down to
## at most one control and keeps it until release, so stick + fire + altitude with three fingers
## work independently. A touch-down in the stick zone places the stick base under the finger
## (floating stick); the stick vector is the finger offset divided by the stick radius, length <= 1.
class_name TouchState
extends RefCounted

## Emitted on touch-down of a button (pause is acted on immediately by the UI).
signal button_pressed(button: TouchLayout.TouchButton)

const NO_FINGER: int = -1

var layout: TouchLayout
## Stick base position while a finger holds the stick (viewport px).
var stick_origin: Vector2 = Vector2.ZERO
var stick_finger: int = NO_FINGER
## Raw stick vector in screen orientation (x right, y down), length <= 1.
var stick_vector: Vector2 = Vector2.ZERO

## Finger index -> TouchLayout.TouchButton.
var _finger_buttons: Dictionary[int, int] = {}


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


func is_stick_active() -> bool:
	return stick_finger != NO_FINGER


func active_fingers() -> int:
	return _finger_buttons.size() + (1 if is_stick_active() else 0)


## Releases every finger (app paused, focus lost, layout change).
func release_all() -> void:
	_finger_buttons.clear()
	stick_finger = NO_FINGER
	stick_vector = Vector2.ZERO


func _on_touch(index: int, position: Vector2, pressed: bool) -> bool:
	if not pressed:
		if index == stick_finger:
			stick_finger = NO_FINGER
			stick_vector = Vector2.ZERO
			return true
		return _finger_buttons.erase(index)
	var button: int = layout.button_at(position)
	if button >= 0:
		_finger_buttons[index] = button
		button_pressed.emit(button)
		return true
	if stick_finger == NO_FINGER and layout.in_stick_zone(position):
		stick_finger = index
		stick_origin = layout.clamp_stick_origin(position)
		_update_stick(position)
		return true
	return false


func _on_drag(index: int, position: Vector2) -> bool:
	if index == stick_finger:
		_update_stick(position)
		return true
	return _finger_buttons.has(index)


func _update_stick(position: Vector2) -> void:
	var offset: Vector2 = (position - stick_origin) / maxf(layout.stick_radius, 1.0)
	stick_vector = offset.limit_length(1.0)
