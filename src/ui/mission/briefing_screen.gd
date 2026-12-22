# SPDX-License-Identifier: GPL-2.0-only
## Mission briefing (M3-07, docs/06-controls-ux.md §3): title, briefing text, map preview,
## objectives (hidden ones are not revealed), recommended role and allowed aircraft; Start opens
## the hangar (M4-03: aircraft and loadout), which loads the mission scene; Back returns to the
## main menu (also Esc, gamepad B/Start, Android back).
## Mission: `SceneRouter.current_params["mission"]` (res:// path), else the template.
class_name BriefingScreen
extends Control

## Emitted before every scene change (tests and probes follow the flow through it).
signal navigation_requested(path: String)

## Map preview side and minimum text column width (fit a 20:9 phone after UiScale, M6-08).
const PREVIEW_MIN: float = 380.0
const TEXT_MIN_WIDTH: float = 480.0
const PARAMS_KEY: String = "mission"
const DEFAULT_MISSION: String = "res://content/missions/_template/mission.tres"
const HANGAR: String = "res://src/ui/mission/hangar.tscn"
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
	Music.play_briefing()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var selected: Variant = SceneRouter.current_params.get(PARAMS_KEY, DEFAULT_MISSION)
	if selected is MissionDef:
		mission = selected
		mission_path = mission.resource_path
	else:
		if selected is String and ResourceLoader.exists(str(selected)):
			mission_path = str(selected)
		mission = load(mission_path)
	_build()


## Objective lines as shown in the briefing: role mark + title; hidden objectives are skipped.
static func objective_lines(def: MissionDef) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for objective: ObjectiveDef in shown_objectives(def):
		out.append("%s%s" % [MissionHud.ROLE_PREFIX[objective.role], TranslationServer.translate(objective.title_key)])
	return out


## Objectives the briefing reveals (hidden-until-active ones that start inactive are skipped).
static func shown_objectives(def: MissionDef) -> Array[ObjectiveDef]:
	var out: Array[ObjectiveDef] = []
	for objective: ObjectiveDef in def.objectives:
		if not (objective.hidden_until_active and not objective.active_at_start):
			out.append(objective)
	return out


## Objective icon (Objective yellow) + text.
static func _objective_row(objective: ObjectiveDef, text: String) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	var icon: TextureRect = TextureRect.new()
	icon.texture = IconSet.objective_icon(objective)
	icon.custom_minimum_size = Vector2(32, 32)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.modulate = UiTheme.OBJECTIVE
	row.add_child(icon)
	var label: Label = UiKit.label(text)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	return row


static func aircraft_line(def: MissionDef) -> String:
	var names: PackedStringArray = PackedStringArray()
	for aircraft: AircraftDef in def.allowed_aircraft:
		names.append(TranslationServer.translate(aircraft.name_key))
	var role: String = TranslationServer.translate(role_key(def.recommended_role))
	return TranslationServer.translate("BRIEFING_RECOMMENDED") % [role, ", ".join(names)]


## Translation key of an aircraft role name ("ROLE_FIGHTER").
static func role_key(role: AircraftDef.Role) -> String:
	return "ROLE_%s" % AircraftDef.Role.keys()[role]


func start_mission() -> void:
	_go(HANGAR, hangar_params())


func hangar_params() -> Dictionary:
	var params: Dictionary = {HangarScreen.PARAMS_KEY: mission_path if mission_path != "" else mission}
	if SceneRouter.current_params.has(CampaignService.PARAM):
		params[CampaignService.PARAM] = SceneRouter.current_params[CampaignService.PARAM]
	var ids: Variant = SceneRouter.current_params.get(AircraftUnlocks.UNLOCKS_KEY)
	if ids is Array:
		var unlocked: Array = ids
		params[AircraftUnlocks.UNLOCKS_KEY] = unlocked.duplicate()
	return params


## Back to the campaign map inside a campaign, else to the main menu.
func go_back() -> void:
	_go(CampaignMap.exit_path(SceneRouter.current_params), CampaignMap.exit_params(SceneRouter.current_params))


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
	var margin: SafeAreaMargin = SafeAreaMargin.new()
	add_child(margin)
	var columns: HBoxContainer = UiKit.hbox()
	margin.add_child(columns)
	_preview = MapPreview.new()
	_preview.name = "MapPreview"
	_preview.custom_minimum_size = Vector2(PREVIEW_MIN, PREVIEW_MIN)
	_preview.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	columns.add_child(_preview)
	_preview.set_mission(mission)
	# The text column scrolls on short (phone) screens; the buttons stay reachable by focus or drag.
	var scroll: ScrollContainer = UiKit.scroll_area()
	columns.add_child(scroll)
	var text: VBoxContainer = UiKit.vbox()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(text)
	text.add_child(_wrapped(UiKit.label(tr(mission.title_key), UiTheme.TITLE)))
	var briefing: Label = UiKit.label(tr(mission.briefing_key))
	briefing.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	briefing.custom_minimum_size = Vector2(TEXT_MIN_WIDTH, 0)
	text.add_child(briefing)
	text.add_child(UiKit.label(tr("BRIEFING_OBJECTIVES"), UiTheme.HEADING))
	var lines: PackedStringArray = objective_lines(mission)
	var shown: Array[ObjectiveDef] = shown_objectives(mission)
	for i: int in lines.size():
		text.add_child(_objective_row(shown[i], lines[i]))
	text.add_child(_wrapped(UiKit.label(aircraft_line(mission), UiTheme.DIM)))
	var buttons: HBoxContainer = UiKit.hbox()
	text.add_child(buttons)
	start_button = UiKit.button(tr("BRIEFING_START"), start_mission, UiSounds.CONFIRM)
	start_button.name = "StartButton"
	back_button = UiKit.button(tr("UI_BACK"), go_back, UiSounds.BACK)
	back_button.name = "BackButton"
	buttons.add_child(start_button)
	buttons.add_child(back_button)
	UiKit.focus_chain([start_button, back_button])


static func _wrapped(label: Label) -> Label:
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


## Scene change through SceneRouter; `navigate = false` only reports it (tests).
func _go(path: String, params: Dictionary = {}) -> void:
	navigation_requested.emit(path)
	if navigate:
		SceneRouter.goto(path, params)
