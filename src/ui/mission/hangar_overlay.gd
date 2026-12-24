# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Hangar overlay of the in-flight aircraft swap (M7-05; gameplay in src/mission/aircraft_swap.gd).
##
## Hidden unless the mission has a hangar stop. While the player is landed on the airfield
## (`AircraftSwap.available`) a "Hangar" button shows at the bottom of the screen; it, the hangar
## action (H / gamepad Back) or a tap opens the list of the other allowed aircraft with the tree
## paused through `GameClock`. Choosing one swaps the aircraft and resumes; "Take off" resumes
## without a swap; Back / Esc / gamepad B closes the list. The overlay closes by itself when the
## swap stops being available (the player left the airfield before choosing).
class_name HangarOverlay
extends CanvasLayer

signal opened
signal closed

const LAYER: int = 45

var controller: MissionController
var swap: AircraftSwap
var hangar_button: Button
var take_off_button: Button
## Mission aircraft id -> its choice button in the open list.
var choice_buttons: Dictionary[StringName, Button] = {}

var _list: Control
var _list_box: VBoxContainer
var _corner: Control


func _ready() -> void:
	InputActions.install()
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_refresh(false)
	var found: MissionController = get_parent().get_node_or_null(^"MissionController") as MissionController
	if found == null:
		return
	if found.is_running():
		bind(found)
	else:
		found.mission_ready.connect(bind.bind(found), CONNECT_ONE_SHOT)


## Connects to a running mission; stays hidden when the mission has no hangar stop.
func bind(p_controller: MissionController) -> void:
	controller = p_controller
	if controller.aircraft_swap == null:
		return
	controller.mission_finished.connect(func(_r: MissionResult) -> void: _close(false), CONNECT_ONE_SHOT)
	attach(controller.aircraft_swap)


## Follows one hangar stop (bind() calls it; tests use it without a mission scene).
func attach(p_swap: AircraftSwap) -> void:
	swap = p_swap
	swap.available_changed.connect(_on_available_changed)
	_refresh(swap.available)


func is_open() -> bool:
	return _list.visible


func open() -> void:
	if swap == null or not swap.available or is_open() or GameClock.is_paused():
		return
	for child: Node in _list_box.get_children():
		if child is Button:
			child.queue_free()
	choice_buttons.clear()
	var buttons: Array[Button] = []
	for def: AircraftDef in swap.choices():
		var button: Button = UiKit.button(ActCompletePanel.aircraft_name(def.id), choose.bind(def))
		button.name = "Choice_%s" % def.id
		_list_box.add_child(button)
		choice_buttons[def.id] = button
		buttons.append(button)
	take_off_button = UiKit.button(tr("HANGAR_TAKE_OFF"), _close.bind(true), UiSounds.BACK)
	take_off_button.name = "TakeOff"
	_list_box.add_child(take_off_button)
	buttons.append(take_off_button)
	UiKit.focus_chain(buttons)
	GameClock.set_paused(true)
	_list.visible = true
	_corner.visible = false
	buttons[0].grab_focus()
	opened.emit()


## Swaps to `def` and resumes the mission.
func choose(def: AircraftDef) -> void:
	_close(true)
	swap.swap(def)


func _close(resume: bool) -> void:
	if not is_open():
		return
	_list.visible = false
	if resume:
		GameClock.set_paused(false)
	_refresh(swap != null and swap.available)
	closed.emit()


func _on_available_changed(available: bool) -> void:
	if not available and is_open():
		_close(true)
	_refresh(available)


func _refresh(available: bool) -> void:
	_corner.visible = available and not is_open()


func _unhandled_input(event: InputEvent) -> void:
	if is_open():
		if event.is_action_pressed(InputActions.PAUSE) or event.is_action_pressed(&"ui_cancel"):
			get_viewport().set_input_as_handled()
			_close(true)
	elif _corner.visible and event.is_action_pressed(InputActions.HANGAR):
		get_viewport().set_input_as_handled()
		open()


func _build() -> void:
	# Full-screen safe-area frame that lets touches through; only the button takes input.
	var safe: SafeAreaMargin = SafeAreaMargin.new()
	safe.name = "Corner"
	safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(safe)
	_corner = safe
	hangar_button = UiKit.button(tr("HANGAR_BUTTON"), open)
	hangar_button.name = "HangarButton"
	hangar_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	hangar_button.size_flags_vertical = Control.SIZE_SHRINK_END
	safe.add_child(hangar_button)
	_list_box = UiKit.centered_panel(self, "List")
	_list = get_node(^"List")
	_list_box.add_child(UiKit.label(tr("HANGAR_SWAP_TITLE"), UiTheme.HEADING))
	_list.visible = false
