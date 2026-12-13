# SPDX-License-Identifier: GPL-2.0-only
## Dogfight setup panel of the placeholder main menu: difficulty, enemy fighters, AA guns.
## Large stepper buttons, usable with touch, mouse and gamepad focus. `start_requested` carries the
## scene parameters for `DogfightDirector` (`SceneRouter` key "dogfight").
class_name DogfightSetup
extends PanelContainer

signal start_requested(params: Dictionary)
signal closed

const FONT_SIZE: int = 30
const MAX_AA: int = 6

var difficulty: Difficulty.Level = Difficulty.Level.PILOT
var fighters: int = 3
var aa_guns: int = 2

var _difficulty_label: Label
var _fighters_label: Label
var _aa_label: Label
var _start: Button


func _ready() -> void:
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 18)
	add_child(box)
	var title: Label = _label("Dogfight")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	_difficulty_label = _row(box, "Difficulty", _step_difficulty)
	_fighters_label = _row(box, "Enemy fighters", _step_fighters)
	_aa_label = _row(box, "AA guns", _step_aa)
	var actions: HBoxContainer = HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override(&"separation", 24)
	box.add_child(actions)
	var back: Button = _button("Back")
	back.pressed.connect(func() -> void: closed.emit())
	actions.add_child(back)
	_start = _button("Start")
	_start.name = "Start"
	_start.pressed.connect(func() -> void: start_requested.emit(params()))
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
	_difficulty_label.text = Difficulty.name_of(difficulty).capitalize()
	_fighters_label.text = str(fighters)
	_aa_label.text = str(aa_guns)


func _row(box: VBoxContainer, caption: String, step: Callable) -> Label:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 16)
	box.add_child(row)
	var name_label: Label = _label(caption)
	name_label.custom_minimum_size = Vector2(300, 0)
	row.add_child(name_label)
	var minus: Button = _button("<")
	minus.name = caption.replace(" ", "") + "Down"
	minus.pressed.connect(step.bind(-1))
	row.add_child(minus)
	var value: Label = _label("")
	value.custom_minimum_size = Vector2(160, 0)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(value)
	var plus: Button = _button(">")
	plus.name = caption.replace(" ", "") + "Up"
	plus.pressed.connect(step.bind(1))
	row.add_child(plus)
	return value


func _label(text: String) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.add_theme_font_size_override(&"font_size", FONT_SIZE)
	return label


func _button(text: String) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(96, 72)
	button.add_theme_font_size_override(&"font_size", FONT_SIZE)
	return button
