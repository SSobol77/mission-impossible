# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Pre-mission hangar (M4-03, docs/06-controls-ux.md §3): every aircraft the player owns, the mission's
## recommended ones first and the best of them marked (M8-30; locked ones shown but not selectable), the selected
## aircraft as a 3D model on the turntable of the hangar picture (look of the owner's design since M8-14;
## HangarStage), stat bars and its loadout variants.
## Launch starts the mission with the choice in the SceneRouter params
## (`MissionController.AIRCRAFT_KEY` = AircraftDef path, `LOADOUT_KEY` = loadout id); Back returns
## to the briefing (also Esc, gamepad B/Start, Android back).
## Mission: `SceneRouter.current_params["mission"]`; unlocks: `AircraftUnlocks.UNLOCKS_KEY` param
## or `AircraftUnlocks.defaults()` (tier 1) until the campaign save exists (M5-01).
class_name HangarScreen
extends Control

## Emitted before every scene change (tests and probes follow the flow through it).
signal navigation_requested(path: String)
signal selection_changed(aircraft_id: StringName, loadout_id: StringName)

## Below this viewport width the side columns are narrow and the text is small (M6-08).
const COMPACT_BELOW_WIDTH: float = 1500.0
const PARAMS_KEY: String = "mission"
const DEFAULT_MISSION: String = "res://content/missions/_template/mission.tres"
const MISSION_SCENE: String = "res://src/mission/mission_sandbox.tscn"
const BRIEFING: String = "res://src/ui/mission/briefing.tscn"
## Model shown for definitions without their own `model_scene` (the aircraft scene's default).
const DEFAULT_MODEL: String = "res://assets/aircraft/blue/fighter_t1/ac_blu_fighter_t1.glb"
## Widths of the side columns on wide and on compact screens. Phones list the aircraft as small icons (M8-25); the
## name of the chosen one stands in the details.
const LIST_WIDTH: Vector2 = Vector2(373, 88)
## Title plate of compact screens, with its chevrons.
const COMPACT_PLATE_WIDTH: float = 236.0
const DETAILS_WIDTH: Vector2 = Vector2(479, 340)
## Side view on a phone button, dp.
const SIDE_VIEW_BADGE: Vector2 = Vector2(42, 24)
const SIDE_VIEW_WIDE: Vector2 = Vector2(58, 33)
const AIRCRAFT_BUTTON_HEIGHT: Vector2 = Vector2(132, UiKit.TOUCH_TARGET)
## Least width of the stat bars and of their captions.
const STAT_BAR_WIDTH: Vector2 = Vector2(80, 40)
const CAPTION_WIDTH: Vector2 = Vector2(126, 84)
const STATS: Array[StringName] = [&"speed", &"agility", &"armor", &"firepower", &"ordnance", &"radar"]
const STAT_KEYS: PackedStringArray = [
	"HANGAR_STAT_SPEED",
	"HANGAR_STAT_AGILITY",
	"HANGAR_STAT_ARMOR",
	"HANGAR_STAT_FIREPOWER",
	"HANGAR_STAT_ORDNANCE",
	"HANGAR_STAT_RADAR",
]
## Values mapped to a full bar: just above the best aircraft with its strongest loadout and all
## upgrades (M8-61), so that no bar is cut off. A test fails when the content outgrows them.
const STAT_FULL: Dictionary[StringName, float] = {
	&"speed": 152.0, &"agility": 114.0, &"armor": 740.0, &"firepower": 400.0, &"ordnance": 4400.0, &"radar": 1450.0
}
## Badge of a locked aircraft.
const LOCKED_TINT: Color = Color(0.5, 0.5, 0.55, 0.8)
## Name of the mark of the recommended aircraft's button, and the size of its star.
const RECOMMENDED_MARK: String = "Recommended"
const STAR_SIZE: float = 24.0
## Lamps of an upgrade button ("n/3" in its text).
const UPGRADE_LEVELS: int = 3

## Narrow columns and small text, chosen from the viewport size.
var compact: bool = false
## False in tests: scene changes are only reported via `navigation_requested`.
var navigate: bool = true
var mission_path: String = DEFAULT_MISSION
var mission: MissionDef
var unlocks: AircraftUnlocks
var selected: AircraftDef
## The aircraft this mission suits best (M8-30); it is marked and selected first, the choice stays with the player.
var recommended: AircraftDef
var campaign: CampaignService
var upgrade_buttons: Dictionary[String, Button] = {}
var selected_loadout: StringName = &""
var launch_button: Button
var back_button: Button
## Arms of the selected loadout on the preview model (M4-12, M8-53).
var stores: WeaponMounts = WeaponMounts.new()
## Aircraft id -> its list button (locked ones are disabled).
var aircraft_buttons: Dictionary[StringName, Button] = {}
## Loadout id -> its toggle button (rebuilt for each aircraft).
var loadout_buttons: Dictionary[StringName, Button] = {}

## Aircraft of the list, recommended ones first.
var _listed: Array[AircraftDef] = []
var _balance: Label
var _performance: Label
var _name: Label
var _role: Label
var _weapons: Label
## Takes the place of `_weapons` in the slim version (M8-101); null elsewhere.
var _figures: FiguresList
var _bars: Dictionary[StringName, ProgressBar] = {}
var _loadout_box: VBoxContainer
var _loadout_group: ButtonGroup
var _list_scroll: ScrollContainer = null
var _captions: Dictionary[StringName, Label] = {}
var _lamps: Dictionary[String, Array] = {}
var _stage: HangarStage
var _tools: Control
var _stats: PanelContainer
var _stage_buttons: Array[Button] = []
var _details: VBoxContainer
var _details_panel: PanelContainer
var _actions: BoxContainer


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
	recommended = unlocks.recommended(mission)
	_listed = unlocks.listed(mission)
	_build()
	var choices: Array[AircraftDef] = unlocks.selectable(mission)
	if not choices.is_empty():
		select_aircraft(choices[0].id)
	_focus()


# --- Pure helpers (tested) ---


## Stat bar values 0..1 of `def` (see STAT_FULL): speed = max speed, agility = turn rate,
## armour = HP + 10 × armour, firepower = DPS of the fixed gun and of every turret, ordnance = secondary damage ×
## ammo, radar = radar range.
static func stat_values(def: AircraftDef) -> Dictionary[StringName, float]:
	var gun: WeaponDef = _weapon(def.primary_weapon_id)
	var dps: float = gun.damage * gun.fire_rate if gun != null else 0.0
	for turret: TurretDef in def.turrets:
		var turret_gun: WeaponDef = _weapon(turret.weapon_id)
		dps += turret_gun.damage * turret_gun.fire_rate if turret_gun != null else 0.0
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
	if not def.turrets.is_empty():
		var barrels: int = 0
		for turret: TurretDef in def.turrets:
			barrels += _weapon(turret.weapon_id).barrels
		parts.append(TranslationServer.translate("HANGAR_TURRETS") % [def.turrets.size(), barrels])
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
		TranslationServer.translate("HANGAR_PERFORMANCE")
		% [roundi(def.max_speed * PilotStatus.KMH), def.max_hp, roundi(def.power_scale * 100)]
	)


## The same without the speed, which the list of figures tells.
static func condition_text(def: AircraftDef) -> String:
	return TranslationServer.translate("HANGAR_CONDITION") % [def.max_hp, roundi(def.power_scale * 100)]


static func _weapon(weapon_id: StringName) -> WeaponDef:
	return WeaponMounts.weapon(weapon_id)


# --- Selection ---


## Selects any aircraft the player owns; false (no change) otherwise.
func select_aircraft(aircraft_id: StringName) -> bool:
	for def: AircraftDef in _listed:
		if def.id == aircraft_id and unlocks.is_unlocked(def):
			selected = def
			_rebuild_loadouts()
			var ids: Array[StringName] = def.loadout_ids()
			var first: StringName = def.gun_loadout_id() if mission.needs_air_kills() else &""
			if first == &"" and not ids.is_empty():
				first = ids[0]
			select_loadout(first)
			_show_model(def)
			for id: StringName in aircraft_buttons:
				aircraft_buttons[id].button_pressed = id == aircraft_id
				if id == aircraft_id and _list_scroll != null and _list_scroll.is_inside_tree():
					_list_scroll.ensure_control_visible.call_deferred(aircraft_buttons[id])
				if not compact:
					_captions[id].visible = id == aircraft_id or aircraft_buttons[id].disabled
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
		_performance.text = performance_text(def) if _figures == null else condition_text(def)
		for track: String in upgrade_buttons:
			var price: int = CampaignService.ECONOMY.price(state, def.upgrade_id(), track)
			var level: int = CampaignService.ECONOMY.level(state, def.upgrade_id(), track)
			var cost: String = tr("HANGAR_COST") % price if price > 0 else tr("HANGAR_MAX")
			upgrade_buttons[track].text = tr("HANGAR_UPGRADE_ROW") % [tr("UPGRADE_" + track.to_upper()), level, cost]
			upgrade_buttons[track].disabled = price <= 0 or price > state.credits
			for i: int in _lamps[track].size():
				var lamp: Panel = _lamps[track][i]
				lamp.theme_type_variation = UiScreenTheme.LAMP_ON if i < level else UiScreenTheme.LAMP
	_name.text = tr(def.name_key)
	_role.text = "%s · T%d" % [tr(BriefingScreen.role_key(def.role)), def.tier]
	if recommended != null and def.id == recommended.id:
		_role.text += " · " + tr(&"HANGAR_RECOMMENDED_SHORT")
	_weapons.text = weapons_line(def)
	if mission.needs_camera() and def.special_ability_id != Aircraft.RECON_CAMERA_ABILITY:
		_weapons.text += "   " + tr(&"HANGAR_CAMERA_POD")
	if _figures != null:
		_weapons.visible = not _figures.show_aircraft(def)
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
		var b: Button = UiScreenTheme.button(
			tr(loadout.name_key),
			select_loadout.bind(loadout.id),
			UiSounds.TOGGLE,
			UiScreenTheme.small(UiScreenTheme.CHOICE_BUTTON, compact)
		)
		b.name = "Loadout_%s" % loadout.id
		b.custom_minimum_size.x = 0.0
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.toggle_mode = true
		b.button_group = _loadout_group
		_loadout_box.add_child(b)
		loadout_buttons[loadout.id] = b
	_loadout_box.visible = not loadout_buttons.is_empty()
	_focus()


func _show_model(def: AircraftDef) -> void:
	var look: AircraftDef = HomeSide.look(def)
	var scene: PackedScene = look.model_scene if look.model_scene != null else load(DEFAULT_MODEL) as PackedScene
	_stage.show_model(scene, look.gear_scene, look.parked_pitch_deg, look.team)
	_show_stores()


## Arms the preview like the aircraft that will fly: effective definition (aircraft + loadout).
func _show_stores() -> void:
	if _stage.model == null or selected == null:
		return
	stores.build(_stage.model, effective_definition(), HomeSide.look(selected).arms)


## Keeps the focus where it is while that button can still be pressed, else moves it to the launch button.
func _focus() -> void:
	if launch_button == null or not is_inside_tree():
		return
	var focused: BaseButton = get_viewport().gui_get_focus_owner() as BaseButton
	if focused == null or focused.disabled or focused.is_queued_for_deletion():
		launch_button.grab_focus()


func _build() -> void:
	compact = is_compact(get_viewport_rect().size.x) or UiScreenTheme.is_compact(get_viewport_rect().size)
	var room: TextureRect = UiScreenTheme.backdrop("hangar_room")
	var scene: Control = Control.new()
	scene.name = "Scene"
	scene.clip_contents = true
	scene.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scene.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(scene)
	scene.add_child(room)
	_stage = HangarStage.new()
	_stage.backdrop = room
	_stage.name = "Preview"
	_stage.confined = compact
	scene.add_child(_stage)
	var margin: SafeAreaMargin = SafeAreaMargin.new()
	add_child(margin)
	var columns: HBoxContainer = UiKit.hbox()
	margin.add_child(columns)
	columns.add_child(_build_list())
	var middle: VBoxContainer = _build_middle()
	columns.add_child(middle)
	columns.add_child(_build_side())
	# Drags between the columns reach the model behind them.
	for passive: Control in [margin, columns, middle]:
		passive.mouse_filter = Control.MOUSE_FILTER_IGNORE


## True when a viewport `width` units wide is too narrow for the columns of the design.
static func is_compact(width: float) -> bool:
	return width < COMPACT_BELOW_WIDTH


## Wide (x) or compact (y) value of a pair.
func _fit(pair: Vector2) -> float:
	return pair.y if compact else pair.x


func _label(text: String, variation: StringName) -> Label:
	return UiScreenTheme.label(text, UiScreenTheme.small(variation, compact))


## Title plate and the scrolling aircraft list; both start at the left edge of the screen.
func _build_list() -> MarginContainer:
	var bleed: MarginContainer = MarginContainer.new()
	bleed.theme_type_variation = UiScreenTheme.BLEED_MARGIN
	bleed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var column: VBoxContainer = UiKit.vbox(UiScreenTheme.TIGHT_COLUMN)
	column.custom_minimum_size.x = _fit(LIST_WIDTH)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bleed.add_child(column)
	var plate: PanelContainer = PanelContainer.new()
	plate.theme_type_variation = UiScreenTheme.TITLE_PLATE
	var title: Label = _label(tr(&"HANGAR_TITLE"), UiScreenTheme.NAME if compact else UiScreenTheme.PLATE)
	plate.add_child(title)
	if compact:
		# The title is wider than the icons under it; the column stays as narrow as they are.
		title.autowrap_mode = TextServer.AUTOWRAP_OFF
		plate.custom_minimum_size.x = COMPACT_PLATE_WIDTH
		var holder: Control = Control.new()
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(plate)
		var keep_height: Callable = func() -> void: holder.custom_minimum_size.y = plate.size.y
		plate.resized.connect(keep_height)
		column.add_child(holder)
	else:
		column.add_child(plate)
	var panel: PanelContainer = PanelContainer.new()
	panel.theme_type_variation = UiScreenTheme.LIST_PANEL
	column.add_child(panel)
	var scroll: ScrollContainer = UiKit.scroll_area()
	_list_scroll = scroll
	panel.add_child(scroll)
	var inner: MarginContainer = MarginContainer.new()
	inner.theme_type_variation = &"" if compact else UiScreenTheme.LIST_MARGIN
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(inner)
	var list: VBoxContainer = UiKit.vbox(UiScreenTheme.TIGHT_COLUMN if compact else &"")
	inner.add_child(list)
	for def: AircraftDef in _listed:
		if not compact and def == recommended:
			list.add_child(_recommended_line())
		list.add_child(_aircraft_button(def))
	# The panel is as tall as the list, or as the screen allows; then the list scrolls.
	var fit: Callable = func() -> void:
		var room: float = bleed.size.y - plate.get_combined_minimum_size().y - 40.0
		scroll.custom_minimum_size.y = clampf(inner.get_combined_minimum_size().y, 0.0, maxf(room, 0.0))
	inner.minimum_size_changed.connect(fit)
	bleed.resized.connect(fit)
	return bleed


## Button of an aircraft: badge of its role on the left with "ACTIVE" under it while it is selected, or
## "locked". On phones only the badge, with the tier under it where a role appears twice.
## Aircraft of the same role and tier (M8-29) show their side view there instead of the badge.
func _aircraft_button(def: AircraftDef) -> Button:
	var b: Button = UiScreenTheme.button(
		"" if compact else tr(def.name_key),
		_on_aircraft_pressed.bind(def.id),
		UiSounds.TAP,
		UiScreenTheme.AIRCRAFT_BUTTON_SMALL if compact else UiScreenTheme.AIRCRAFT_BUTTON
	)
	b.name = "Aircraft_%s" % def.id
	b.toggle_mode = true
	b.custom_minimum_size = Vector2(UiKit.TOUCH_TARGET if compact else 0.0, _fit(AIRCRAFT_BUTTON_HEIGHT))
	var badge: VBoxContainer = UiKit.vbox(UiScreenTheme.TIGHT_COLUMN)
	badge.alignment = BoxContainer.ALIGNMENT_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if compact:
		badge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	else:
		badge.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
		badge.offset_left = 8.0
		badge.offset_right = UiScreenTheme.BADGE_WIDTH
	# Two aircraft of one role differ by their tier.
	var same_role: int = 0
	var same_tier: int = 0
	for other: AircraftDef in _listed:
		same_role += 1 if other.role == def.role else 0
		same_tier += 1 if other.role == def.role and other.tier == def.tier else 0
	var show_tier: bool = compact and same_role > 1
	var role: String = AircraftDef.Role.keys()[def.role]
	var icon: Texture2D = IconSet.unit_icon(StringName(role.to_lower()), def.team == Team.Faction.BLUE)
	var icon_size: Vector2 = Vector2.ONE * (30.0 if show_tier else _fit(Vector2(60, 44)))
	if same_tier > 1:
		var side: Texture2D = BriefingScreen.side_view(def)
		if side != null:
			icon = side
			icon_size = SIDE_VIEW_BADGE if compact else SIDE_VIEW_WIDE
	var icon_rect: TextureRect = UiScreenTheme.image(icon, icon_size)
	badge.add_child(icon_rect)
	var caption: Label = UiKit.label(tr(&"HANGAR_ACTIVE"), UiScreenTheme.BADGE)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.visible = false
	if compact:
		b.tooltip_text = tr(def.name_key)
		caption.text = "T%d" % def.tier
		caption.visible = show_tier
	badge.add_child(caption)
	b.add_child(badge)
	_captions[def.id] = caption
	if not unlocks.is_unlocked(def):
		b.disabled = true
		if not compact:
			caption.text = tr(&"HANGAR_LOCKED_SHORT")
			caption.visible = true
		icon_rect.modulate = LOCKED_TINT
		b.tooltip_text = tr(&"HANGAR_LOCKED")
	if compact and def == recommended:
		b.add_child(_recommended_star())
	aircraft_buttons[def.id] = b
	return b


## Star in the corner of the recommended aircraft's button (phones).
func _recommended_star() -> TextureRect:
	var star: TextureRect = UiScreenTheme.image(UiScreenTheme.picture("icon_star"), Vector2.ONE * STAR_SIZE)
	star.name = RECOMMENDED_MARK
	star.modulate = UiScreenTheme.GOLD
	star.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	star.position += Vector2(4.0, -4.0)
	return star


## Star and word over the recommended aircraft's button (wide screens).
func _recommended_line() -> HBoxContainer:
	var line: HBoxContainer = UiKit.hbox(UiScreenTheme.ROW)
	line.name = RECOMMENDED_MARK
	line.modulate = UiScreenTheme.GOLD
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(UiScreenTheme.image(UiScreenTheme.picture("icon_star"), Vector2.ONE * STAR_SIZE))
	line.add_child(UiKit.label(tr(&"HANGAR_RECOMMENDED"), UiScreenTheme.CAPTION))
	return line


## Free space for the model, its controls and the stat bars under it.
func _build_middle() -> VBoxContainer:
	var middle: VBoxContainer = UiKit.vbox()
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.alignment = BoxContainer.ALIGNMENT_END
	var row: HBoxContainer = UiKit.hbox()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not compact:
		var hint: TurntableHint = TurntableHint.new()
		hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hint.size_flags_stretch_ratio = 2.0
		hint.size_flags_vertical = Control.SIZE_SHRINK_END
		row.add_child(hint)
	var tools: VBoxContainer = UiKit.vbox(UiScreenTheme.TIGHT_COLUMN)
	tools.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icons: HBoxContainer = UiKit.hbox(UiScreenTheme.ROW)
	icons.alignment = BoxContainer.ALIGNMENT_CENTER
	icons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tools.add_child(icons)
	var actions: Dictionary[StringName, Callable] = {
		&"icon_zoom_in": _stage.zoom_by.bind(HangarStage.ZOOM_STEP),
		&"icon_zoom_out": _stage.zoom_by.bind(1.0 / HangarStage.ZOOM_STEP),
		&"icon_rotate": _stage.toggle_spin,
	}
	for icon: StringName in actions:
		var b: Button = UiScreenTheme.button("", actions[icon], UiSounds.TAP, UiScreenTheme.ICON_BUTTON)
		b.name = "Stage_%s" % icon
		b.custom_minimum_size = Vector2(UiKit.TOUCH_TARGET, UiKit.TOUCH_TARGET)
		b.icon = IconSet.texture(icon)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icons.add_child(b)
		_stage_buttons.append(b)
	if not compact:
		var caption: Label = UiKit.label(tr(&"HANGAR_VIEW"), UiScreenTheme.NOTE)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tools.add_child(caption)
	row.add_child(tools)
	if not compact:
		var gap: Control = Control.new()
		gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(gap)
	middle.add_child(row)
	_tools = row
	if compact:
		# The controls stand above the model, where a phone has room for them.
		var space: Control = Control.new()
		space.size_flags_vertical = Control.SIZE_EXPAND_FILL
		space.mouse_filter = Control.MOUSE_FILTER_IGNORE
		middle.add_child(space)
	_stats = _build_stats()
	middle.add_child(_stats)
	# Deferred: the container has placed its children only after this signal.
	middle.sort_children.connect(_arrange_stage, CONNECT_DEFERRED)
	return middle


## Puts the model into the space above the stat bars.
func _arrange_stage() -> void:
	var middle: Control = _stats.get_parent_control()
	var top: float = _tools.position.y + _tools.size.y if compact else 0.0
	var free: Rect2 = Rect2(0.0, top, middle.size.x, _stats.position.y - top)
	free.position += middle.global_position - global_position
	_stage.arrange(free)


func _build_stats() -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.theme_type_variation = UiScreenTheme.STATS_PANEL
	# Phones get two columns, so that the panel leaves the height to the aircraft (M8-25).
	var rows: GridContainer = GridContainer.new()
	rows.theme_type_variation = UiScreenTheme.STATS_GRID
	rows.columns = 2 if compact else 1
	panel.add_child(rows)
	for i: int in STATS.size():
		var row: HBoxContainer = UiKit.hbox(UiScreenTheme.ROW)
		var caption: Label = UiKit.label(tr(STAT_KEYS[i]), UiScreenTheme.small(UiScreenTheme.STAT, compact))
		row.add_child(caption)
		var bar: ProgressBar = ProgressBar.new()
		bar.name = "Stat_%s" % STATS[i]
		bar.theme_type_variation = UiScreenTheme.STAT_BAR
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(_fit(STAT_BAR_WIDTH), 18)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(bar)
		rows.add_child(row)
		_bars[STATS[i]] = bar
	# The bars of a column start at the end of its longest caption, in every language and text size.
	var align: Callable = func() -> void:
		for column: int in rows.columns:
			var widest: float = _fit(CAPTION_WIDTH)
			for i: int in range(column, STATS.size(), rows.columns):
				widest = maxf(widest, (rows.get_child(i).get_child(0) as Label).get_minimum_size().x)
			for i: int in range(column, STATS.size(), rows.columns):
				(rows.get_child(i).get_child(0) as Label).custom_minimum_size.x = widest
	panel.ready.connect(align)
	return panel


## Details of the selected aircraft (scrolling when they are longer than the panel); Launch and Back stay
## visible under them (QA F3).
func _build_side() -> VBoxContainer:
	var side: VBoxContainer = UiKit.vbox()
	side.custom_minimum_size.x = _fit(DETAILS_WIDTH)
	side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_details = _build_details()
	_details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_details_panel = PanelContainer.new()
	_details_panel.theme_type_variation = UiScreenTheme.DETAILS_PANEL
	var scroll: ScrollContainer = UiKit.scroll_area()
	scroll.add_child(_details)
	_details_panel.add_child(scroll)
	side.add_child(_details_panel)
	var gap: Control = Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	side.add_child(gap)
	launch_button = UiScreenTheme.button(
		tr(&"HANGAR_LAUNCH"), launch, UiSounds.CONFIRM, UiScreenTheme.small(UiScreenTheme.GOLD_BUTTON, compact)
	)
	launch_button.name = "LaunchButton"
	back_button = UiScreenTheme.button(tr(&"HANGAR_BACK"), go_back, UiSounds.BACK, UiScreenTheme.STEEL_BUTTON, "back")
	back_button.name = "BackButton"
	# Side by side on phones: the details get the height of a button.
	_actions = UiKit.hbox() if compact else UiKit.vbox()
	if compact:
		back_button.text = ""
		back_button.tooltip_text = tr(&"HANGAR_BACK")
		back_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		back_button.custom_minimum_size.x = UiKit.TOUCH_TARGET
		_actions.add_child(back_button)
		launch_button.custom_minimum_size.x = 0.0
		launch_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_actions.add_child(launch_button)
	else:
		_actions.add_child(launch_button)
		_actions.add_child(back_button)
	side.add_child(_actions)
	var fit: Callable = func() -> void:
		var room: float = side.size.y - _actions.get_combined_minimum_size().y - 90.0
		scroll.custom_minimum_size.y = clampf(_details.get_combined_minimum_size().y, 0.0, maxf(room, 0.0))
	_details.minimum_size_changed.connect(fit)
	side.resized.connect(fit)
	return side


func _build_details() -> VBoxContainer:
	var box: VBoxContainer = UiKit.vbox(UiScreenTheme.COLUMN)
	_name = _label("", UiScreenTheme.NAME)
	box.add_child(_name)
	box.add_child(HSeparator.new())
	_role = _label("", UiScreenTheme.DIM_NOTE)
	box.add_child(_role)
	_weapons = _label("", UiScreenTheme.STAT)
	box.add_child(_weapons)
	if SlimBuild.has_new_flight():
		_figures = FiguresList.new(compact)
		box.add_child(_figures)
	if not compact:
		box.add_child(_label(tr(&"HANGAR_LOADOUT"), UiScreenTheme.NAME))
		box.add_child(HSeparator.new())
	_loadout_box = UiKit.vbox(UiScreenTheme.COLUMN)
	_loadout_box.name = "Loadouts"
	box.add_child(_loadout_box)
	if campaign != null:
		_performance = _label("", UiScreenTheme.DIM_NOTE)
		box.add_child(_performance)
		var credits: HBoxContainer = UiKit.hbox(UiScreenTheme.ROW)
		_balance = UiKit.label("", UiScreenTheme.small(UiScreenTheme.REWARD, compact))
		credits.add_child(_balance)
		credits.add_child(UiScreenTheme.image(UiScreenTheme.picture("icon_medal"), Vector2(30, 42)))
		box.add_child(credits)
		for track: String in EconomyDef.TRACKS:
			var upgrade: Button = UiScreenTheme.button(
				"", _buy.bind(track), UiSounds.TAP, UiScreenTheme.small(UiScreenTheme.UPGRADE_BUTTON, compact), track
			)
			upgrade.name = "Upgrade_%s" % track
			upgrade.custom_minimum_size.x = 0.0
			upgrade.disabled = true
			upgrade_buttons[track] = upgrade
			_lamps[track] = _add_lamps(upgrade)
			box.add_child(upgrade)
	return box


## Three level lamps at the right end of an upgrade button.
static func _add_lamps(button: Button) -> Array[Panel]:
	var column: VBoxContainer = UiKit.vbox(UiScreenTheme.TIGHT_COLUMN)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	column.offset_left = -48.0
	column.offset_right = -24.0
	button.add_child(column)
	var out: Array[Panel] = []
	for i: int in UPGRADE_LEVELS:
		var lamp: Panel = Panel.new()
		lamp.theme_type_variation = UiScreenTheme.LAMP
		lamp.custom_minimum_size = Vector2(24, 10)
		lamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(lamp)
		out.append(lamp)
	return out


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
