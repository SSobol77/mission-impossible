# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Menu navigation with arrow keys, D-pad and stick on every screen (M8-23), autoload `MenuNavigator`.
##
## Godot moves the focus itself; just before it does, this node sets the neighbour of the focused control to the
## one that `MenuFocus` chooses, so a slider still takes left and right for its value. It also turns the tabs of a
## tab bar around at both ends, and gives the focus back when a press finds none (e.g. after a mouse click closed
## a page). Screens only choose their first focused item. In flight there is nothing to focus, so keys fly.
extends Node

const DIRECTIONS: Dictionary[StringName, Vector2] = {
	&"ui_left": Vector2.LEFT, &"ui_right": Vector2.RIGHT, &"ui_up": Vector2.UP, &"ui_down": Vector2.DOWN
}
const SIDES: Dictionary[Vector2, Side] = {
	Vector2.LEFT: SIDE_LEFT, Vector2.RIGHT: SIDE_RIGHT, Vector2.UP: SIDE_TOP, Vector2.DOWN: SIDE_BOTTOM
}

## Item that had the focus last; it gets it back when it can still be used.
var _last: Control


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_viewport().gui_focus_changed.connect(func(control: Control) -> void: _last = control)


func _input(event: InputEvent) -> void:
	var direction: Vector2 = direction_of(event)
	if direction != Vector2.ZERO and steer(direction):
		get_viewport().set_input_as_handled()


## Direction that `event` presses now, or zero. A stick counts once per push.
static func direction_of(event: InputEvent) -> Vector2:
	for action: StringName in DIRECTIONS:
		if not event.is_action(action):
			continue
		var is_pressed: bool = event.is_action_pressed(action, true)
		if event is InputEventJoypadMotion:
			is_pressed = Input.is_action_just_pressed(action)
		if is_pressed:
			return DIRECTIONS[action]
	return Vector2.ZERO


## Prepares the move of the focus in `direction`. Returns true when nothing is left for Godot to do.
func steer(direction: Vector2) -> bool:
	var owner_control: Control = get_viewport().gui_get_focus_owner()
	var items: Array[MenuFocus.Item] = MenuFocus.items(get_tree().root)
	if items.is_empty():
		return false
	var from: MenuFocus.Item = MenuFocus.find(owner_control, items)
	if from == null:
		var back: MenuFocus.Item = MenuFocus.find(_last, items) if is_instance_valid(_last) else null
		(back if back != null else items[0]).control.grab_focus()
		return true
	if owner_control is TabBar and direction.x != 0.0 and _turn_tabs(owner_control as TabBar, int(direction.x)):
		return true
	var target: MenuFocus.Item = MenuFocus.next(from, direction, items)
	if target != null:
		owner_control.set_focus_neighbor(SIDES[direction], owner_control.get_path_to(target.control))
	return false


## From the last tab to the first one and back; between them the tab bar moves by itself.
static func _turn_tabs(bar: TabBar, step: int) -> bool:
	var usable: Array[int] = []
	for i: int in bar.tab_count:
		if not bar.is_tab_disabled(i) and not bar.is_tab_hidden(i):
			usable.append(i)
	if usable.size() < 2 or bar.current_tab != (usable[-1] if step > 0 else usable[0]):
		return false
	bar.current_tab = usable[0] if step > 0 else usable[-1]
	return true
