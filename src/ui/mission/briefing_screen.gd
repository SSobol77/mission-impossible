# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Mission briefing (M3-07, docs/06-controls-ux.md §3; look of the owner's design since M8-14): title, briefing
## text, framed map preview, objectives (hidden ones are not revealed), recommended role and allowed aircraft;
## Start opens the hangar (M4-03: aircraft and loadout), which loads the mission scene; Back returns to the
## main menu (also Esc, gamepad B/Start, Android back).
## Mission: `SceneRouter.current_params["mission"]` (res:// path), else the template.
class_name BriefingScreen
extends Control

## Emitted before every scene change (tests and probes follow the flow through it).
signal navigation_requested(path: String)

## Map preview side and minimum text column width (fit a 20:9 phone after UiScale, M6-08).
const PREVIEW_MIN: float = 380.0
## Largest part of the width the preview may take (tablets).
const PREVIEW_SHARE: float = 0.45
const TEXT_MIN_WIDTH: float = 440.0
## Side view of an aircraft (tools/gen_briefing_art.gd), "%s" = clan and aircraft id.
const SIDE_VIEW: String = "res://assets/ui/briefing/ui_%s_side_%s.png"
## Height of the text column beside the frame, and of its buttons, on the 1080-unit design.
const COLUMN_SHARE: float = 0.9
## Text columns narrower than this keep the normal button text.
const LARGE_BUTTONS_WIDTH: float = 950.0
const EAGLE_WIDTH: float = 95.0
const BUTTON_HEIGHT: float = 108.0
const COMPACT_BUTTON: Vector2 = Vector2(240, UiKit.TOUCH_TARGET)
const SIDE_TINT: Color = Color(0.74, 0.79, 0.82, 1.0)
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
var _columns: HBoxContainer
var _side: VBoxContainer
var _title: Label
var _eagle: TextureRect
var _text: VBoxContainer
var _labels: Dictionary[Label, StringName] = {}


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


static func side_view_path(aircraft: AircraftDef) -> String:
	return SIDE_VIEW % ["red" if aircraft.team == Team.Faction.RED else "blu", aircraft.id]


## Side view of an aircraft as the player sees it (`HomeSide.look`), or null.
static func side_view(aircraft: AircraftDef) -> Texture2D:
	var path: String = side_view_path(HomeSide.look(aircraft))
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


## Objective icon in gold, a star for optional objectives, and the text.
func _objective_row(objective: ObjectiveDef) -> HBoxContainer:
	var row: HBoxContainer = UiKit.hbox(UiScreenTheme.ROW)
	var icon: TextureRect = UiScreenTheme.image(IconSet.objective_icon(objective), Vector2(62, 56))
	if objective is ReconTargetsDef:
		icon.texture = UiScreenTheme.picture("icon_camera")
	elif objective is DestroyTargetsDef:
		icon.texture = UiScreenTheme.picture("icon_crosshair")
	else:
		icon.modulate = UiScreenTheme.GOLD
	row.add_child(icon)
	var text: String = tr(objective.title_key)
	var prefix: String = MissionHud.ROLE_PREFIX[objective.role]
	if objective.role in [ObjectiveDef.Role.SECONDARY, ObjectiveDef.Role.BONUS] and prefix.contains("★"):
		var star: TextureRect = UiScreenTheme.image(UiScreenTheme.picture("icon_star"), Vector2(26, 26))
		star.modulate = UiScreenTheme.GOLD
		row.add_child(star)
	else:
		text = prefix + text
	row.add_child(_label(text, UiScreenTheme.TEXT))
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
	add_child(UiScreenTheme.backdrop("screen_wall"))
	var margin: SafeAreaMargin = SafeAreaMargin.new()
	add_child(margin)
	_columns = UiKit.hbox(UiScreenTheme.WIDE_COLUMNS)
	margin.add_child(_columns)
	_preview = MapPreview.new()
	_preview.name = "MapPreview"
	_preview.custom_minimum_size = Vector2(PREVIEW_MIN, PREVIEW_MIN)
	_columns.add_child(_preview)
	_preview.set_mission(mission)
	# The text scrolls on short (phone) screens; Start and Back stay visible under it.
	var text: VBoxContainer = UiKit.vbox()
	_text = text
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_child(_title_row())
	var panel: PanelContainer = PanelContainer.new()
	panel.theme_type_variation = UiScreenTheme.TEXT_PANEL
	var briefing: Label = _label(tr(mission.briefing_key), UiScreenTheme.TEXT)
	briefing.custom_minimum_size = Vector2(TEXT_MIN_WIDTH - 2.0 * 36.0, 0)
	panel.add_child(briefing)
	text.add_child(panel)
	var heading: HBoxContainer = UiKit.hbox(UiScreenTheme.ROW)
	heading.add_child(UiScreenTheme.image(UiScreenTheme.picture("icon_chevrons"), Vector2(38, 42)))
	heading.add_child(_label(tr("BRIEFING_OBJECTIVES"), UiScreenTheme.GOLD_HEADING))
	text.add_child(heading)
	for objective: ObjectiveDef in shown_objectives(mission):
		text.add_child(_objective_row(objective))
	text.add_child(HSeparator.new())
	text.add_child(_aircraft_row())
	start_button = UiScreenTheme.button(
		tr("BRIEFING_START"), start_mission, UiSounds.CONFIRM, UiScreenTheme.GOLD_BUTTON
	)
	start_button.name = "StartButton"
	back_button = UiScreenTheme.button(tr("UI_BACK"), go_back, UiSounds.BACK, UiScreenTheme.STEEL_BUTTON, "back")
	back_button.name = "BackButton"
	var buttons: HBoxContainer = UiKit.hbox()
	for button: Button in [start_button, back_button]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		buttons.add_child(button)
	_side = UiKit.pinned_column(text, buttons)
	_side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_side.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_columns.add_child(_side)
	resized.connect(_apply_layout)
	_columns.resized.connect(_apply_layout)
	text.minimum_size_changed.connect(_apply_layout, CONNECT_DEFERRED)
	_apply_layout()
	start_button.grab_focus()


func _title_row() -> HBoxContainer:
	var row: HBoxContainer = UiKit.hbox(UiScreenTheme.ROW)
	_eagle = UiScreenTheme.image(UiScreenTheme.picture("icon_eagle"), Vector2(EAGLE_WIDTH, 87))
	row.add_child(_eagle)
	var bracket: PanelContainer = PanelContainer.new()
	bracket.theme_type_variation = UiScreenTheme.TITLE_BRACKET
	_title = _label(tr(mission.title_key), UiScreenTheme.GOLD_TITLE)
	bracket.add_child(_title)
	row.add_child(bracket)
	return row


## "Recommended: <role>   Aircraft: <names>" with dim captions, and the first aircraft from the side.
func _aircraft_row() -> HBoxContainer:
	var row: HBoxContainer = UiKit.hbox(UiScreenTheme.ROW)
	var line: HFlowContainer = HFlowContainer.new()
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var captions: PackedStringArray = tr("BRIEFING_RECOMMENDED").split("%s")
	var values: Array[PackedStringArray] = [PackedStringArray([tr(role_key(mission.recommended_role))]), []]
	for aircraft: AircraftDef in mission.allowed_aircraft:
		var last: bool = aircraft == mission.allowed_aircraft[-1]
		values[1].append(tr(aircraft.name_key) + ("" if last else ","))
	for i: int in values.size():
		if i > 0:
			var gap: Control = Control.new()
			gap.custom_minimum_size.x = 24.0
			line.add_child(gap)
		if i < captions.size():
			line.add_child(_plain(captions[i].strip_edges(), UiScreenTheme.CAPTION))
		for value: String in values[i]:
			line.add_child(_plain(value, UiScreenTheme.VALUE))
	row.add_child(line)
	if not mission.allowed_aircraft.is_empty():
		var picture: Texture2D = side_view(mission.allowed_aircraft[0])
		if picture != null:
			var side: TextureRect = UiScreenTheme.image(picture, Vector2(116, 58))
			side.modulate = SIDE_TINT
			row.add_child(side)
	return row


func _label(text: String, variation: StringName) -> Label:
	var label: Label = UiScreenTheme.label(text, variation)
	_labels[label] = variation
	return label


## One-line label for the flowing row.
func _plain(text: String, variation: StringName) -> Label:
	var label: Label = UiKit.label(text, variation)
	_labels[label] = variation
	return label


## Preview as tall as the screen allows, text column of the same height, small text on phones.
func _apply_layout() -> void:
	var compact: bool = UiScreenTheme.is_compact(size)
	_columns.theme_type_variation = UiTheme.WIDE_ROW if compact else UiScreenTheme.WIDE_COLUMNS
	for label: Label in _labels:
		label.theme_type_variation = UiScreenTheme.small(_labels[label], compact)
	# A wide title may have pushed the frame past the screen; measured from that size it would never come back (M8-57).
	var margins: Vector2 = (_columns.get_parent() as Control).size - _columns.size
	var room: Vector2 = _columns.size.min(size - margins)
	if room.x <= 0.0 or room.y <= 0.0:
		return
	var frame: Vector2 = MapPreview.frame_rect(Vector2(room.x * PREVIEW_SHARE, room.y)).size
	_preview.custom_minimum_size = Vector2(maxf(frame.x, PREVIEW_MIN), PREVIEW_MIN)
	_text.theme_type_variation = UiScreenTheme.COLUMN if compact else UiScreenTheme.LOOSE_COLUMN
	_eagle.custom_minimum_size = Vector2(EAGLE_WIDTH, 87.0) * (0.62 if compact else 1.0)
	for button: Button in [start_button, back_button]:
		button.custom_minimum_size = COMPACT_BUTTON if compact else Vector2(UiKit.MIN_BUTTON.x, BUTTON_HEIGHT)
	var column: float = room.x - _preview.custom_minimum_size.x - (24.0 if compact else 58.0)
	var large: bool = column >= LARGE_BUTTONS_WIDTH and not compact
	start_button.theme_type_variation = UiScreenTheme.GOLD_BUTTON if not large else UiScreenTheme.GOLD_BUTTON_LARGE
	back_button.theme_type_variation = UiScreenTheme.STEEL_BUTTON if not large else UiScreenTheme.STEEL_BUTTON_LARGE
	start_button.size_flags_stretch_ratio = 1.08
	# The bracket closes right behind the title; a long title wraps at the end of the column.
	var width: float = (
		_title
		. get_theme_font(&"font")
		. get_string_size(_title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, _title.get_theme_font_size(&"font_size"))
		. x
	)
	var beside: float = _eagle.custom_minimum_size.x + 12.0 + 44.0
	_title.custom_minimum_size.x = maxf(minf(ceilf(width) + 2.0, column - beside), 0.0)
	# As tall as the frame allows, taller when the text needs it (tablets), scrolling at the screen's end.
	var needed: float = _text.get_combined_minimum_size().y + start_button.custom_minimum_size.y + 24.0
	_side.custom_minimum_size.y = room.y if compact else minf(room.y, maxf(frame.y * COLUMN_SHARE, needed))


## Scene change through SceneRouter; `navigate = false` only reports it (tests).
func _go(path: String, params: Dictionary = {}) -> void:
	navigation_requested.emit(path)
	if navigate:
		SceneRouter.goto(path, params)
