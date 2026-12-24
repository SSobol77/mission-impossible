# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## UI-HUD-WING wingman command radial (M4-06, docs/assets/14-ui.md §4): a toggle button opens three
## command buttons (Attack my target, Cover me, Engage ground) arranged around it, or on touch screens in a
## column beside the action buttons (`place_beside`). Keyboard 1/2/3
## and gamepad D-pad left / Y / D-pad right issue the commands directly, radial open or not.
## Hidden while there is no living wingman. Commands go through the explicit command method
## `WingmanSquad.command_all()` (docs/03-architecture.md §2 rule 4).
class_name HudWingmanRadial
extends Control

## `issued` = the command the squad actually took (ATTACK_TARGET without a target becomes COVER).
signal command_selected(requested: AiInputSource.Command, issued: AiInputSource.Command)

const BUTTON_SIZE: Vector2 = Vector2(UiKit.TOUCH_TARGET, UiKit.TOUCH_TARGET)
## Option button centres relative to the toggle centre (left, up, right).
const OPTION_OFFSETS: Array[Vector2] = [Vector2(-88, 0), Vector2(0, -88), Vector2(88, 0)]
const COMMANDS: Array[AiInputSource.Command] = [
	AiInputSource.Command.ATTACK_TARGET, AiInputSource.Command.COVER, AiInputSource.Command.ENGAGE_GROUND
]
const LABEL_KEYS: Array[StringName] = [&"HUD_WING_ATTACK", &"HUD_WING_COVER", &"HUD_WING_GROUND"]
const ACTIONS: Array[StringName] = [
	InputActions.WINGMAN_ATTACK, InputActions.WINGMAN_COVER, InputActions.WINGMAN_GROUND
]

var squad: WingmanSquad
var is_open: bool = false
var toggle_button: Button
var option_buttons: Array[Button] = []

var _offsets: Array[Vector2] = OPTION_OFFSETS


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	toggle_button = _make_button(IconSet.unit_icon(&"fighter", true), tr(&"HUD_WING_TITLE"))
	toggle_button.name = "Toggle"
	toggle_button.pressed.connect(toggle)
	add_child(toggle_button)
	for i: int in COMMANDS.size():
		var b: Button = _make_button(_option_icon(i), tr(LABEL_KEYS[i]))
		b.name = "Option%d" % i
		b.pressed.connect(select.bind(COMMANDS[i]))
		b.visible = false
		add_child(b)
		option_buttons.append(b)
	resized.connect(_layout)
	_layout()
	visible = false


func bind(p_squad: WingmanSquad) -> void:
	squad = p_squad
	squad.wingman_lost.connect(func(_w: Aircraft) -> void: refresh())
	refresh()


## Shows the radial only while at least one wingman lives.
func refresh() -> void:
	visible = squad != null and squad.alive_count() > 0
	if not visible:
		set_open(false)


func toggle() -> void:
	set_open(not is_open)


func set_open(value: bool) -> void:
	is_open = value
	for b: Button in option_buttons:
		b.visible = value


## Puts the toggle at `centre` and the option buttons in a column from `first_option` down (parent coordinates).
func place_beside(centre: Vector2, first_option: Vector2) -> void:
	_offsets = []
	for i: int in COMMANDS.size():
		_offsets.append(first_option - centre + Vector2(0.0, i * OPTION_OFFSETS[2].x))
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	size = BUTTON_SIZE
	position = centre - BUTTON_SIZE * 0.5
	_layout()


## Issues `command` to the squad and closes the radial.
func select(command: AiInputSource.Command) -> void:
	if squad == null or squad.alive_count() == 0:
		return
	var issued: AiInputSource.Command = squad.command_all(command)
	set_open(false)
	UiSounds.play(UiSounds.CONFIRM if issued == command else UiSounds.ERROR)
	command_selected.emit(command, issued)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	for i: int in ACTIONS.size():
		if InputMap.has_action(ACTIONS[i]) and event.is_action_pressed(ACTIONS[i]):
			select(COMMANDS[i])
			get_viewport().set_input_as_handled()
			return


static func _option_icon(index: int) -> Texture2D:
	match index:
		0:
			return IconSet.texture(&"objective_destroy")
		1:
			return IconSet.texture(&"objective_protect")
	return IconSet.unit_icon(&"tank", true)


func _make_button(texture: Texture2D, tooltip: String) -> Button:
	var b: Button = Button.new()
	b.icon = texture
	b.expand_icon = true
	b.theme_type_variation = UiFlightTheme.ROUND
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.tooltip_text = tooltip
	b.custom_minimum_size = BUTTON_SIZE
	b.size = BUTTON_SIZE
	b.focus_mode = Control.FOCUS_NONE
	return b


func _layout() -> void:
	if toggle_button == null:
		return
	var centre: Vector2 = size * 0.5
	toggle_button.position = centre - BUTTON_SIZE * 0.5
	for i: int in option_buttons.size():
		option_buttons[i].position = centre + _offsets[i] - BUTTON_SIZE * 0.5
