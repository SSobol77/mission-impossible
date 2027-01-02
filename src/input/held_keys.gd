# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Keeps the keys of the flight true when the window loses the keyboard for a moment (M8-106, docs/06-controls-ux.md):
## a screenshot, a notification or a shortcut of the desktop takes it, the release of a key never arrives, and the
## game would hold that key until it is pressed again. Then the opposite key does nothing.
##
##   keyboard lost   every key of the game counts as released
##   still held      the keyboard repeats it: it counts as pressed again
##
## Also tells `FlightRecorder` what the keyboard did.
class_name HeldKeys
extends Node

## An action of `InputActions` (or FOCUS) began or ended.
signal noticed(what: StringName, is_on: bool)

const FOCUS: StringName = &"focus"


func _ready() -> void:
	name = "HeldKeys"
	# Keys are also let go in the pause menu.
	process_mode = Node.PROCESS_MODE_ALWAYS


func _input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null:
		return
	if not key.echo:
		var action: StringName = action_of(key.physical_keycode)
		if action != &"":
			noticed.emit(action, key.pressed)
	elif action_of(key.physical_keycode) != &"" and not Input.is_physical_key_pressed(key.physical_keycode):
		_send(key.physical_keycode, true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		release_all()
		noticed.emit(FOCUS, false)
	elif what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		noticed.emit(FOCUS, true)


## Lets go of every key that belongs to an action.
static func release_all() -> void:
	for action: StringName in InputActions.all():
		for event: InputEvent in InputMap.action_get_events(action):
			var key: InputEventKey = event as InputEventKey
			if key != null and Input.is_physical_key_pressed(key.physical_keycode):
				_send(key.physical_keycode, false)


## The action that this key belongs to, "" for any other key.
static func action_of(code: Key) -> StringName:
	for action: StringName in InputActions.all():
		for event: InputEvent in InputMap.action_get_events(action):
			var key: InputEventKey = event as InputEventKey
			if key != null and code != KEY_NONE and key.physical_keycode == code:
				return action
	return &""


static func _send(code: Key, is_pressed: bool) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = is_pressed
	Input.parse_input_event(event)
