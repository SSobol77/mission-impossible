# SPDX-License-Identifier: GPL-2.0-only
## Pre-mission hangar (M4-03, docs/06-controls-ux.md §3): the mission's allowed aircraft (locked
## ones shown but not selectable), a turntable 3D preview, stat bars and the loadout variants of
## the selected aircraft. Launch starts the mission with the choice in the SceneRouter params
## (`MissionController.AIRCRAFT_KEY` = AircraftDef path, `LOADOUT_KEY` = loadout id); Back returns
## to the briefing (also Esc, gamepad B/Start, Android back).
## Mission: `SceneRouter.current_params["mission"]`; unlocks: `AircraftUnlocks.UNLOCKS_KEY` param
## or `AircraftUnlocks.defaults()` (tier 1) until the campaign save exists (M5-01).
class_name HangarScreen
extends Control

## Emitted before every scene change (tests and probes follow the flow through it).
signal navigation_requested(path: String)
signal selection_changed(aircraft_id: StringName, loadout_id: StringName)

## Below this viewport width the hangar uses two columns (M6-08).
const COMPACT_BELOW_WIDTH: float = 1500.0
const PARAMS_KEY: String = "mission"
const DEFAULT_MISSION: String = "res://content/missions/_template/mission.tres"
const MISSION_SCENE: String = "res://src/mission/mission_sandbox.tscn"
const BRIEFING: String = "res://src/ui/mission/briefing.tscn"
## Model shown for definitions without their own `model_scene` (the aircraft scene's default).
const DEFAULT_MODEL: String = "res://assets/aircraft/blue/fighter_t1/ac_blu_fighter_t1.glb"
const TURNTABLE_DEG_S: float = 24.0
const STATS: Array[StringName] = [&"speed", &"agility", &"armor", &"firepower", &"ordnance", &"radar"]
const STAT_KEYS: PackedStringArray = [
	"HANGAR_STAT_SPEED",
	"HANGAR_STAT_AGILITY",
	"HANGAR_STAT_ARMOR",
	"HANGAR_STAT_FIREPOWER",
	"HANGAR_STAT_ORDNANCE",
	"HANGAR_STAT_RADAR",
]
## Values mapped to a full bar (above the T3 baseline so tiers stay distinguishable).
const STAT_FULL: Dictionary[StringName, float] = {
	&"speed": 180.0, &"agility": 130.0, &"armor": 330.0, &"firepower": 140.0, &"ordnance": 1600.0, &"radar": 1600.0
}
const WEAPON_PATH: String = "res://content/weapons/%s.tres"

## False in tests: scene changes are only reported via `navigation_requested`.
## Two-column layout (preview inside the details column), chosen from the viewport width.
var compact: bool = false
var navigate: bool = true
var mission_path: String = DEFAULT_MISSION
var mission: MissionDef
var unlocks: AircraftUnlocks
var selected: AircraftDef
var campaign: CampaignService
var upgrade_buttons: Dictionary[String, Button] = {}
var selected_loadout: StringName = &""
var launch_button: Button
var back_button: Button
## Stores of the selected loadout under the preview model (M4-12).
var stores: WeaponMounts = WeaponMounts.new()
## Aircraft id -> its list button (locked ones are disabled).
var aircraft_buttons: Dictionary[StringName, Button] = {}
## Loadout id -> its toggle button (rebuilt for each aircraft).
var loadout_buttons: Dictionary[StringName, Button] = {}

var _balance: Label
var _performance: Label
var _name: Label
var _role: Label
var _weapons: Label
var _bars: Dictionary[StringName, ProgressBar] = {}
var _loadout_box: HFlowContainer
var _loadout_group: ButtonGroup
var _pivot: Node3D
var _camera: Camera3D
var _model: Node3D


func _ready() -> void:
	InputActions.install()
	Music.play_briefing()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var wanted: Variant = SceneRouter.current_params.get(PARAMS_KEY, DEFAULT_MISSION)
	if wanted is MissionDef:
		# In-memory mission (tests, generated content): passed on as the object itself.
		mission = wanted
		mission_path = mission.resource_path
	else:
		if wanted is String and ResourceLoader.exists(str(wanted)):
			mission_path = str(wanted)
		mission = load(mission_path)
	unlocks = AircraftUnlocks.from_param(SceneRouter.current_params.get(AircraftUnlocks.UNLOCKS_KEY, null))
	var active: Variant = SceneRouter.current_params.get(CampaignService.PARAM)
	if active is CampaignService:
		campaign = active
	_build()
	var choices: Array[AircraftDef] = unlocks.selectable(mission)
	if not choices.is_empty():
		select_aircraft(choices[0].id)
	_focus()


func _process(delta: float) -> void:
	if _pivot != null:
		_pivot.rotate_y(deg_to_rad(TURNTABLE_DEG_S) * delta)


# --- Pure helpers (tested) ---


## Stat bar values 0..1 of `def` (see STAT_FULL): speed = max speed, agility = turn rate,
## armour = HP + 10 × armour, firepower = primary (or turret) DPS, ordnance = secondary damage ×
## ammo, radar = radar range.
static func stat_values(def: AircraftDef) -> Dictionary[StringName, float]:
	var gun: WeaponDef = _weapon(def.primary_weapon_id)
	if gun == null:
		gun = _weapon(def.turret_weapon_id)
	var dps: float = gun.damage * gun.fire_rate if gun != null else 0.0
	var secondary: WeaponDef = _weapon(def.secondary_weapon_id)
	var ordnance: float = secondary.damage * def.secondary_ammo if secondary != null else 0.0
	var raw: Dictionary[StringName, float] = {
		&"speed": def.max_speed,
		&"agility": def.max_turn_rate,
		&"armor": def.max_hp + 10.0 * def.armor,
		&"firepower": dps * def.power_scale,
		&"ordnance": ordnance * def.power_scale,
		&"radar": def.radar_range,
	}
	var out: Dictionary[StringName, float] = {}
	for stat: StringName in STATS:
		out[stat] = clampf(raw[stat] / STAT_FULL[stat], 0.0, 1.0)
	return out


## "Primary: …   Secondary: … ×n   Flares ×n" for the definition (after loadout).
static func weapons_line(def: AircraftDef) -> String:
	var parts: PackedStringArray = PackedStringArray()
	var gun: WeaponDef = _weapon(def.primary_weapon_id)
	if gun != null:
		parts.append(TranslationServer.translate(gun.name_key))
	var turret: WeaponDef = _weapon(def.turret_weapon_id)
	if turret != null:
		parts.append(TranslationServer.translate(turret.name_key))
	var secondary: WeaponDef = _weapon(def.secondary_weapon_id)
	if secondary != null and def.secondary_ammo > 0:
		parts.append("%s ×%d" % [TranslationServer.translate(secondary.name_key), def.secondary_ammo])
	if def.special_ability_id == Aircraft.FLARES_ABILITY and def.special_charges > 0:
		parts.append(TranslationServer.translate("HANGAR_FLARES") % def.special_charges)
	if def.special_ability_id == Aircraft.RECON_CAMERA_ABILITY:
		parts.append(TranslationServer.translate("HANGAR_RECON"))
	if def.mark != null:
		parts.append(TranslationServer.translate("HANGAR_MARK"))
	return "   ".join(parts)


## Translated "speed · HP · power" line of the upgraded definition (EconomyDef.summary is the debug form).
static func performance_text(def: AircraftDef) -> String:
	return (
		TranslationServer.translate("HANGAR_PERFORMANCE") % [def.max_speed, def.max_hp, roundi(def.power_scale * 100)]
	)


static func _weapon(weapon_id: StringName) -> WeaponDef:
	if weapon_id == &"":
		return null
	var path: String = WEAPON_PATH % weapon_id
	return load(path) as WeaponDef if ResourceLoader.exists(path) else null


# --- Selection ---


## Selects an allowed, unlocked aircraft; false (no change) otherwise.
func select_aircraft(aircraft_id: StringName) -> bool:
	for def: AircraftDef in unlocks.selectable(mission):
		if def.id == aircraft_id:
			selected = def
			_rebuild_loadouts()
			var ids: Array[StringName] = def.loadout_ids()
			select_loadout(ids[0] if not ids.is_empty() else &"")
			_show_model(def)
			for id: StringName in aircraft_buttons:
				aircraft_buttons[id].button_pressed = id == aircraft_id
			return true
	return false


## Selects a loadout of the selected aircraft ("" = base loadout); false when unknown.
func select_loadout(loadout_id: StringName) -> bool:
	if selected == null:
		return false
	if loadout_id != &"" and selected.find_loadout(loadout_id) == null:
		return false
	selected_loadout = loadout_id
	for id: StringName in loadout_buttons:
		loadout_buttons[id].button_pressed = id == loadout_id
	_refresh_details()
	_show_stores()
	selection_changed.emit(selected.id, selected_loadout)
	return true


## The definition the mission will use (selected aircraft with its loadout applied).
func effective_definition() -> AircraftDef:
	if selected == null:
		return null
	var base: AircraftDef = selected.with_loadout(selected_loadout)
	return campaign.modified_aircraft(base) if campaign != null else base


## SceneRouter params for the mission scene.
func launch_params() -> Dictionary:
	var params: Dictionary = briefing_params()
	if selected != null:
		params[MissionController.AIRCRAFT_KEY] = selected.resource_path if selected.resource_path != "" else selected
		params[MissionController.LOADOUT_KEY] = String(selected_loadout)
	return params


func launch() -> void:
	if selected == null:
		UiSounds.play(UiSounds.ERROR)
		return
	_go(MISSION_SCENE, launch_params())


func go_back() -> void:
	_go(BRIEFING, briefing_params())


func briefing_params() -> Dictionary:
	var params: Dictionary = {PARAMS_KEY: mission_path if mission_path != "" else mission}
	if SceneRouter.current_params.has(CampaignService.PARAM):
		params[CampaignService.PARAM] = SceneRouter.current_params[CampaignService.PARAM]
	if not unlocks.unlocked_ids.is_empty():
		params[AircraftUnlocks.UNLOCKS_KEY] = unlocks.unlocked_ids.keys()
	return params


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(InputActions.PAUSE):
		get_viewport().set_input_as_handled()
		go_back()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		go_back()


# --- View ---


func stat_bar(stat: StringName) -> ProgressBar:
	return _bars[stat]


func weapons_text() -> String:
	return _weapons.text


func _refresh_details() -> void:
	var def: AircraftDef = effective_definition()
	if campaign != null:
		var state: CampaignState = campaign.snapshot()
		_balance.text = tr("CAMPAIGN_CREDITS") % state.credits
		_performance.text = performance_text(def)
		for track: String in upgrade_buttons:
			var price: int = CampaignService.ECONOMY.price(state, def.id, track)
			var level: int = CampaignService.ECONOMY.level(state, def.id, track)
			var cost: String = tr("HANGAR_COST") % price if price > 0 else tr("HANGAR_MAX")
			upgrade_buttons[track].text = tr("HANGAR_UPGRADE_ROW") % [tr("UPGRADE_" + track.to_upper()), level, cost]
			upgrade_buttons[track].disabled = price <= 0 or price > state.credits
	_name.text = tr(def.name_key)
	_role.text = "%s · T%d" % [tr(BriefingScreen.role_key(def.role)), def.tier]
	_weapons.text = weapons_line(def)
	var values: Dictionary[StringName, float] = stat_values(def)
	for stat: StringName in STATS:
		_bars[stat].value = values[stat] * 100.0


func _rebuild_loadouts() -> void:
	for child: Node in _loadout_box.get_children():
		_loadout_box.remove_child(child)
		child.queue_free()
	loadout_buttons.clear()
	_loadout_group = ButtonGroup.new()
	for loadout: LoadoutDef in selected.loadouts:
		var b: Button = UiKit.button(tr(loadout.name_key), select_loadout.bind(loadout.id), UiSounds.TOGGLE)
		b.name = "Loadout_%s" % loadout.id
		b.toggle_mode = true
		b.button_group = _loadout_group
		_loadout_box.add_child(b)
		loadout_buttons[loadout.id] = b
	_loadout_box.visible = not loadout_buttons.is_empty()
	_focus()


func _show_model(def: AircraftDef) -> void:
	if _model != null:
		_pivot.remove_child(_model)
		_model.queue_free()
		_model = null
	var scene: PackedScene = def.model_scene if def.model_scene != null else load(DEFAULT_MODEL)
	_model = scene.instantiate() as Node3D
	_pivot.add_child(_model)
	# Fit the visual model through a complete turn, independently of the gameplay hit radius.
	var radius: float = 0.0
	for child: Node in _model.find_children("*", "MeshInstance3D", true, false):
		var part: MeshInstance3D = child as MeshInstance3D
		var bounds: AABB = part.get_aabb()
		for corner: int in 8:
			var point: Vector3 = _pivot.to_local(part.to_global(bounds.get_endpoint(corner)))
			radius = maxf(radius, point.length())
	var distance: float = maxf(radius, 1.0) / sin(deg_to_rad(_camera.fov * 0.5))
	_camera.position = Vector3(0.0, distance * 0.45, distance)
	_camera.look_at(Vector3.ZERO)
	_show_stores()


## Hangs the secondary weapon of the effective definition (aircraft + loadout) under the preview.
func _show_stores() -> void:
	if _model == null or selected == null:
		return
	var def: AircraftDef = effective_definition()
	var weapon: WeaponDef = _weapon(def.secondary_weapon_id)
	if weapon != null and weapon.kind != WeaponDef.Kind.MISSILE and weapon.kind != WeaponDef.Kind.BOMB:
		weapon = null
	stores.build(_model, weapon, def.secondary_ammo, def.team, def.hardpoints)


func _focus() -> void:
	if launch_button == null:
		return
	var chain: Array[Button] = []
	for id: StringName in aircraft_buttons:
		if not aircraft_buttons[id].disabled:
			chain.append(aircraft_buttons[id])
	for id: StringName in loadout_buttons:
		chain.append(loadout_buttons[id])
	for button: Button in upgrade_buttons.values():
		if not button.disabled:
			chain.append(button)
	chain.append(launch_button)
	chain.append(back_button)
	UiKit.focus_chain(chain)
	if is_inside_tree():
		launch_button.grab_focus()


func _build() -> void:
	var background: ColorRect = ColorRect.new()
	background.color = UiKit.INK
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var margin: SafeAreaMargin = SafeAreaMargin.new()
	add_child(margin)
	var columns: HBoxContainer = UiKit.hbox()
	margin.add_child(columns)
	# List and details scroll on short (phone) screens. Narrow viewports (phones after UiScale) get
	# two columns: the preview and stats move to the top of the details column (M6-08).
	var list_scroll: ScrollContainer = UiKit.scroll_area()
	list_scroll.size_flags_horizontal = Control.SIZE_FILL
	list_scroll.add_child(_build_list())
	columns.add_child(list_scroll)
	var preview: VBoxContainer = _build_preview()
	var details: VBoxContainer = _build_details()
	compact = is_compact(get_viewport_rect().size.x)
	if compact:
		preview.size_flags_horizontal = Control.SIZE_FILL
		details.add_child(preview)
		details.move_child(preview, 0)
	else:
		columns.add_child(preview)
	# Launch and Back stay visible under the scrolling details (QA F3).
	# The wide compact column has room for both side by side, which leaves more height for the details.
	var actions: BoxContainer = UiKit.hbox() if compact else UiKit.vbox()
	for button: Button in [launch_button, back_button]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		actions.add_child(button)
	var details_column: VBoxContainer = UiKit.pinned_column(details, actions)
	details_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL if compact else Control.SIZE_FILL
	columns.add_child(details_column)


## True when a viewport `width` units wide is too narrow for list, preview and details side by side.
static func is_compact(width: float) -> bool:
	return width < COMPACT_BELOW_WIDTH


func _build_list() -> VBoxContainer:
	var list: VBoxContainer = UiKit.vbox()
	list.add_child(UiKit.label(tr(&"HANGAR_TITLE"), UiTheme.TITLE))
	for def: AircraftDef in mission.allowed_aircraft:
		var b: Button = UiKit.button(tr(def.name_key), _on_aircraft_pressed.bind(def.id))
		b.name = "Aircraft_%s" % def.id
		b.toggle_mode = true
		var role: String = AircraftDef.Role.keys()[def.role]
		b.icon = IconSet.unit_icon(StringName(role.to_lower()), def.team == Team.Faction.BLUE)
		b.expand_icon = false
		if not unlocks.is_unlocked(def):
			b.disabled = true
			b.text = "%s · %s" % [tr(def.name_key), tr(&"HANGAR_LOCKED_SHORT")]
			b.tooltip_text = tr(&"HANGAR_LOCKED")
		list.add_child(b)
		aircraft_buttons[def.id] = b
	return list


func _build_preview() -> VBoxContainer:
	var box: VBoxContainer = UiKit.vbox()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var container: SubViewportContainer = SubViewportContainer.new()
	container.name = "Preview"
	container.stretch = true
	container.custom_minimum_size = Vector2(420, 300)
	box.add_child(container)
	var viewport: SubViewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	container.add_child(viewport)
	var environment: WorldEnvironment = WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color(0.75, 0.82, 0.95)
	environment.environment.ambient_light_energy = 0.72
	environment.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.environment.tonemap_exposure = 1.08
	viewport.add_child(environment)
	var light: DirectionalLight3D = DirectionalLight3D.new()
	light.light_color = Color(1.0, 0.904, 0.755)
	light.light_energy = 1.62
	light.rotation_degrees = Vector3(-50.0, 35.0, 0.0)
	viewport.add_child(light)
	_pivot = Node3D.new()
	_pivot.name = "Turntable"
	viewport.add_child(_pivot)
	_camera = Camera3D.new()
	_camera.fov = 40.0
	viewport.add_child(_camera)
	for i: int in STATS.size():
		var row: HBoxContainer = UiKit.hbox()
		var caption: Label = UiKit.label(tr(STAT_KEYS[i]), UiTheme.DIM)
		caption.custom_minimum_size = Vector2(180, 0)
		row.add_child(caption)
		var bar: ProgressBar = ProgressBar.new()
		bar.name = "Stat_%s" % STATS[i]
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(200, 18)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(bar)
		box.add_child(row)
		_bars[STATS[i]] = bar
	return box


func _build_details() -> VBoxContainer:
	var box: VBoxContainer = UiKit.vbox()
	box.custom_minimum_size = Vector2(440, 0)
	_name = UiKit.label("", UiTheme.HEADING)
	box.add_child(_name)
	_role = UiKit.label("", UiTheme.DIM)
	box.add_child(_role)
	_weapons = UiKit.label("")
	_weapons.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_weapons)
	box.add_child(UiKit.label(tr(&"HANGAR_LOADOUT"), UiTheme.HEADING))
	_loadout_box = HFlowContainer.new()
	_loadout_box.name = "Loadouts"
	box.add_child(_loadout_box)
	if campaign != null:
		_performance = UiKit.label("", UiTheme.DIM)
		box.add_child(_performance)
		_balance = UiKit.label("", UiTheme.REWARD)
		box.add_child(_balance)
		for track: String in EconomyDef.TRACKS:
			var upgrade: Button = UiKit.button("", _buy.bind(track))
			upgrade.disabled = true
			upgrade_buttons[track] = upgrade
			box.add_child(upgrade)
	launch_button = UiKit.button(tr(&"HANGAR_LAUNCH"), launch, UiSounds.CONFIRM)
	launch_button.name = "LaunchButton"
	back_button = UiKit.button(tr(&"HANGAR_BACK"), go_back, UiSounds.BACK)
	back_button.name = "BackButton"
	return box


func _buy(track: String) -> void:
	var err: Error = campaign.buy_upgrade(selected, track)
	_refresh_details()
	if err != OK:
		_balance.text = error_string(err)
		UiSounds.play(UiSounds.ERROR)
	_focus()


func _on_aircraft_pressed(aircraft_id: StringName) -> void:
	if not select_aircraft(aircraft_id) and aircraft_buttons.has(aircraft_id):
		aircraft_buttons[aircraft_id].button_pressed = false


## Scene change through SceneRouter; `navigate = false` only reports it (tests).
func _go(path: String, params: Dictionary = {}) -> void:
	navigation_requested.emit(path)
	if navigate:
		SceneRouter.goto(path, params)
