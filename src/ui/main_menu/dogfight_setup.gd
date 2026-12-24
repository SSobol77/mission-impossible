# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Dogfight setup panel of the placeholder main menu: difficulty, enemy fighters, AA guns.
## Large stepper buttons, usable with touch, mouse and gamepad focus. `start_requested` carries the
## scene parameters for `DogfightDirector` (`SceneRouter` key "dogfight").
class_name DogfightSetup
extends PanelContainer

signal start_requested(params: Dictionary)
signal closed

const MAX_AA: int = 6

var difficulty: Difficulty.Level = Difficulty.Level.PILOT
var fighters: int = 3
var aa_guns: int = 2

var _difficulty_label: Label
var _fighters_label: Label
var _aa_label: Label
var _start: Button


func _ready() -> void:
	var box: VBoxContainer = UiKit.vbox()
	add_child(box)
	var title: Label = UiKit.label(tr("MENU_DOGFIGHT"), UiTheme.HEADING)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	_difficulty_label = _row(box, "Difficulty", tr("DOGFIGHT_DIFFICULTY"), _step_difficulty)
	_fighters_label = _row(box, "Enemy fighters", tr("DOGFIGHT_FIGHTERS"), _step_fighters)
	_aa_label = _row(box, "AA guns", tr("DOGFIGHT_AA"), _step_aa)
	var actions: HBoxContainer = UiKit.hbox()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(actions)
	var back: Button = UiKit.button(tr("UI_BACK"), func() -> void: closed.emit(), UiSounds.BACK)
	actions.add_child(back)
	_start = UiKit.button(tr("DOGFIGHT_START"), func() -> void: start_requested.emit(params()), UiSounds.CONFIRM)
	_start.name = "Start"
	actions.add_child(_start)
	_refresh()


func focus_start() -> void:
	_start.grab_focus()


func params() -> Dictionary:
	return {"fighters": fighters, "aa_guns": aa_guns, "difficulty": int(difficulty)}


func _step_difficulty(direction: int) -> void:
	difficulty = clampi(difficulty + direction, Difficulty.Level.RECRUIT, Difficulty.Level.ACE) as Difficulty.Level
	_refresh()


func _step_fighters(direction: int) -> void:
	fighters = clampi(fighters + direction, 1, DogfightConfig.MAX_FIGHTERS)
	_refresh()


func _step_aa(direction: int) -> void:
	aa_guns = clampi(aa_guns + direction, 0, MAX_AA)
	_refresh()


func _refresh() -> void:
	_difficulty_label.text = tr("DIFFICULTY_" + Difficulty.name_of(difficulty))
	_fighters_label.text = str(fighters)
	_aa_label.text = str(aa_guns)


## `node_name` names the stepper buttons (stable for tests); `caption` is the translated label.
func _row(box: VBoxContainer, node_name: String, caption: String, step: Callable) -> Label:
	var row: HBoxContainer = UiKit.hbox()
	box.add_child(row)
	var name_label: Label = UiKit.label(caption)
	name_label.custom_minimum_size = Vector2(300, 0)
	row.add_child(name_label)
	var minus: Button = UiKit.stepper("<", step.bind(-1))
	minus.name = node_name.replace(" ", "") + "Down"
	row.add_child(minus)
	var value: Label = UiKit.label("", UiTheme.HEADING)
	value.custom_minimum_size = Vector2(160, 0)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(value)
	var plus: Button = UiKit.stepper(">", step.bind(1))
	plus.name = node_name.replace(" ", "") + "Up"
	row.add_child(plus)
	return value
