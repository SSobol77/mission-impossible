# SPDX-License-Identifier: GPL-2.0-only
## Mission briefing (M3-07, docs/06-controls-ux.md §3): title, briefing text, map preview,
## objectives (hidden ones are not revealed), recommended role and allowed aircraft; Start loads
## the mission scene, Back returns to the main menu (also Esc, gamepad B/Start, Android back).
## Mission: `SceneRouter.current_params["mission"]` (res:// path), else the template.
class_name BriefingScreen
extends Control

## Emitted before every scene change (tests and probes follow the flow through it).
signal navigation_requested(path: String)

const PARAMS_KEY: String = "mission"
const DEFAULT_MISSION: String = "res://content/missions/_template/mission.tres"
const MISSION_SCENE: String = "res://src/mission/mission_sandbox.tscn"
const MAIN_MENU: String = "res://src/ui/main_menu/main_menu.tscn"

## False in tests: scene changes are only reported via `navigation_requested`.
var navigate: bool = true
var mission_path: String = DEFAULT_MISSION
var mission: MissionDef
var start_button: Button
var back_button: Button

var _preview: MapPreview


func _ready() -> void:
	InputActions.install()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var selected: Variant = SceneRouter.current_params.get(PARAMS_KEY, DEFAULT_MISSION)
	if selected is String and ResourceLoader.exists(str(selected)):
		mission_path = str(selected)
	mission = load(mission_path)
	_build()


## Objective lines as shown in the briefing: role mark + title; hidden objectives are skipped.
static func objective_lines(def: MissionDef) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for objective: ObjectiveDef in def.objectives:
		if objective.hidden_until_active and not objective.active_at_start:
			continue
		out.append("%s%s" % [MissionHud.ROLE_PREFIX[objective.role], TranslationServer.translate(objective.title_key)])
	return out


static func aircraft_line(def: MissionDef) -> String:
	var names: PackedStringArray = PackedStringArray()
	for aircraft: AircraftDef in def.allowed_aircraft:
		names.append(TranslationServer.translate(aircraft.name_key))
	var role: String = AircraftDef.Role.keys()[def.recommended_role]
	return "Recommended: %s   Aircraft: %s" % [role.capitalize(), ", ".join(names)]


func start_mission() -> void:
	_go(MISSION_SCENE, {MissionController.PARAMS_KEY: mission_path})


func go_back() -> void:
	_go(MAIN_MENU)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(InputActions.PAUSE):
		get_viewport().set_input_as_handled()
		go_back()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		go_back()


func _build() -> void:
	var background: ColorRect = ColorRect.new()
	background.color = UiKit.INK
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: StringName in [&"margin_left", &"margin_right", &"margin_top", &"margin_bottom"]:
		margin.add_theme_constant_override(side, 48)
	add_child(margin)
	var columns: HBoxContainer = HBoxContainer.new()
	columns.add_theme_constant_override(&"separation", 40)
	margin.add_child(columns)
	_preview = MapPreview.new()
	_preview.name = "MapPreview"
	_preview.custom_minimum_size = Vector2(560, 560)
	_preview.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	columns.add_child(_preview)
	_preview.set_mission(mission)
	var text: VBoxContainer = VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override(&"separation", 14)
	columns.add_child(text)
	text.add_child(UiKit.label(tr(mission.title_key), 44))
	var briefing: Label = UiKit.label(tr(mission.briefing_key), 24)
	briefing.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	briefing.custom_minimum_size = Vector2(600, 0)
	text.add_child(briefing)
	text.add_child(UiKit.label("Objectives", 30))
	for line: String in objective_lines(mission):
		text.add_child(UiKit.label("▸ " + line, 24))
	text.add_child(UiKit.label(aircraft_line(mission), 22))
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.add_theme_constant_override(&"separation", 24)
	text.add_child(buttons)
	start_button = UiKit.button("Start mission", start_mission)
	start_button.name = "StartButton"
	back_button = UiKit.button("Back", go_back)
	back_button.name = "BackButton"
	buttons.add_child(start_button)
	buttons.add_child(back_button)
	UiKit.focus_chain([start_button, back_button])


## Scene change through SceneRouter; `navigate = false` only reports it (tests).
func _go(path: String, params: Dictionary = {}) -> void:
	navigation_requested.emit(path)
	if navigate:
		SceneRouter.goto(path, params)
