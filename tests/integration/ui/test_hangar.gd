# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Hangar (M4-03, M8-30): every unlocked aircraft is selectable, the recommended one is marked, loadouts change the
## definition, and the choice reaches the mission scene.
extends GdUnitTestSuite

const HANGAR: String = "res://src/ui/mission/hangar.tscn"
const MISSION_SCENE: String = "res://src/mission/mission_sandbox.tscn"
const BRIEFING: String = "res://src/ui/mission/briefing.tscn"
const TEMPLATE: String = "res://content/missions/_template/mission.tres"
const FIGHTER: String = "res://content/aircraft/blue_fighter_t1.tres"
const BOMBER: String = "res://content/aircraft/blue_bomber_t1.tres"
const SCOUT: String = "res://content/aircraft/blue_scout_t1.tres"

var _navigated: Array[String] = []


func before_test() -> void:
	TranslationServer.set_locale("en")
	InputActions.install()
	_navigated = []


func after_test() -> void:
	SceneRouter.current_params = {}


## Template mission allowing the fighter, the bomber and a tier-2 fighter (locked by default).
func _mission() -> MissionDef:
	var m: MissionDef = (load(TEMPLATE) as MissionDef).duplicate()
	var t2: AircraftDef = (load(FIGHTER) as AircraftDef).duplicate()
	t2.id = &"blue_fighter_t2_test"
	t2.tier = 2
	m.allowed_aircraft = [load(FIGHTER), load(BOMBER), t2]
	return m


func _hangar(params: Dictionary) -> HangarScreen:
	SceneRouter.current_params = params
	var screen: HangarScreen = (load(HANGAR) as PackedScene).instantiate()
	screen.navigate = false
	screen.navigation_requested.connect(func(path: String) -> void: _navigated.append(path))
	add_child(screen)
	auto_free(screen)
	return screen


func test_every_unlocked_aircraft_is_selectable() -> void:
	var screen: HangarScreen = _hangar({HangarScreen.PARAMS_KEY: _mission()})
	assert_int(screen.aircraft_buttons.size()).is_equal(10)
	assert_bool(screen.aircraft_buttons[&"blue_fighter_t2_test"].disabled).is_true()
	assert_bool(screen.aircraft_buttons[&"blue_bomber_t1"].disabled).is_false()
	# First selectable aircraft is preselected.
	assert_str(String(screen.selected.id)).is_equal("blue_fighter_t1")
	assert_bool(screen.select_aircraft(&"blue_fighter_t2_test")).is_false()
	assert_str(String(screen.selected.id)).is_equal("blue_fighter_t1")
	# Not named by the mission, but the player owns it (M8-30).
	assert_bool(screen.select_aircraft(&"blue_scout_t1")).is_true()
	assert_str(String(screen.selected.id)).is_equal("blue_scout_t1")
	assert_str(str(screen.launch_params()[MissionController.AIRCRAFT_KEY])).is_equal(SCOUT)
	# Locked aircraft that the mission does not recommend stay out of the list.
	assert_bool(screen.aircraft_buttons.has(&"blue_scout_t2")).is_false()
	assert_bool(screen.select_aircraft(&"blue_bomber_t1")).is_true()
	assert_str(String(screen.selected.id)).is_equal("blue_bomber_t1")


func test_unlocked_tier_two_becomes_selectable() -> void:
	var params: Dictionary = {
		HangarScreen.PARAMS_KEY: _mission(), AircraftUnlocks.UNLOCKS_KEY: ["blue_fighter_t2_test"]
	}
	var screen: HangarScreen = _hangar(params)
	assert_bool(screen.aircraft_buttons[&"blue_fighter_t2_test"].disabled).is_false()
	assert_bool(screen.select_aircraft(&"blue_fighter_t2_test")).is_true()


func test_loadout_changes_the_definition_and_the_stats() -> void:
	var screen: HangarScreen = _hangar({HangarScreen.PARAMS_KEY: _mission()})
	screen.select_aircraft(&"blue_bomber_t1")
	assert_array(screen.loadout_buttons.keys()).contains_exactly(
		[&"bomber_t1_standard", &"bomber_t1_heavy", &"bomber_t1_gunship"]
	)
	# The template mission is an interception: the front guns are preselected (M8-30).
	assert_str(String(screen.selected_loadout)).is_equal("bomber_t1_gunship")
	assert_bool(screen.select_loadout(&"bomber_t1_standard")).is_true()
	var standard: float = screen.stat_bar(&"ordnance").value
	assert_bool(screen.select_loadout(&"bomber_t1_heavy")).is_true()
	var def: AircraftDef = screen.effective_definition()
	assert_int(def.secondary_ammo).is_equal(20)
	assert_int(def.special_charges).is_equal(0)
	assert_float(screen.stat_bar(&"ordnance").value).is_greater(standard)
	assert_str(screen.weapons_text()).contains("×20")
	# The shared content resource is never modified.
	assert_int((load(BOMBER) as AircraftDef).secondary_ammo).is_equal(14)
	assert_bool(screen.select_loadout(&"no_such_loadout")).is_false()


func test_selection_is_passed_to_the_mission() -> void:
	var screen: HangarScreen = _hangar({HangarScreen.PARAMS_KEY: TEMPLATE})
	# The template only allows the fighter.
	screen.select_loadout(&"fighter_t1_flares")
	await await_idle_frame()
	assert_bool(screen.launch_button.has_focus()).is_true()
	screen.launch()
	assert_array(_navigated).contains_exactly([MISSION_SCENE])
	var params: Dictionary = screen.launch_params()
	assert_str(str(params[MissionController.AIRCRAFT_KEY])).is_equal(FIGHTER)
	assert_str(str(params[MissionController.LOADOUT_KEY])).is_equal("fighter_t1_flares")
	# The mission scene flies exactly that choice.
	SceneRouter.current_params = params
	var sandbox: FlightSandbox = (load(MISSION_SCENE) as PackedScene).instantiate()
	sandbox.use_device_input = false
	add_child(sandbox)
	auto_free(sandbox)
	assert_str(String(sandbox.aircraft.definition.id)).is_equal("blue_fighter_t1")
	assert_int(sandbox.aircraft.missile_launcher.ammo_left).is_equal(2)
	assert_int(sandbox.aircraft.flare_charges).is_equal(6)
	# M4-12: the flown aircraft hangs exactly its two missiles.
	assert_int(sandbox.aircraft.mounts.visible_count()).is_equal(2)


func test_bomber_choice_flies_with_bombs() -> void:
	var params: Dictionary = {
		MissionController.PARAMS_KEY: _mission(),
		MissionController.AIRCRAFT_KEY: BOMBER,
		MissionController.LOADOUT_KEY: "bomber_t1_heavy",
	}
	SceneRouter.current_params = params
	var sandbox: FlightSandbox = (load(MISSION_SCENE) as PackedScene).instantiate()
	sandbox.use_device_input = false
	add_child(sandbox)
	auto_free(sandbox)
	assert_str(String(sandbox.aircraft.definition.id)).is_equal("blue_bomber_t1")
	assert_int(sandbox.aircraft.bomb_bay.ammo_left).is_equal(20)
	assert_int(sandbox.aircraft.turrets.size()).is_equal(1)
	assert_int(sandbox.aircraft.mounts.turrets.size()).is_equal(1)
	assert_object(sandbox.aircraft.bomb_pool).is_not_null()


func test_back_returns_to_the_briefing() -> void:
	var screen: HangarScreen = _hangar({HangarScreen.PARAMS_KEY: TEMPLATE})
	screen.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_array(_navigated).contains_exactly([BRIEFING])


func test_launch_and_back_stay_visible_on_a_phone() -> void:
	# QA F3: a 20:9 phone shows about 1500 x 675 units; the details are longer than that.
	var params: Dictionary = {HangarScreen.PARAMS_KEY: _mission(), CampaignService.PARAM: CampaignService.new()}
	var screen: HangarScreen = _hangar(params)
	screen.set_anchors_preset(Control.PRESET_TOP_LEFT)
	screen.size = Vector2(1500, 675)
	await await_idle_frame()
	await await_idle_frame()
	for button: Button in [screen.launch_button, screen.back_button]:
		assert_bool(screen.get_global_rect().encloses(button.get_global_rect())).is_true()


func test_no_stat_bar_is_cut_off() -> void:
	# M8-61: a full bar stands above every aircraft with its strongest loadout and all upgrades.
	var economy: EconomyDef = load("res://content/campaign/economy.tres") as EconomyDef
	var highest: Dictionary[StringName, float] = {}
	for file: String in DirAccess.get_files_at("res://content/aircraft"):
		var base: AircraftDef = load("res://content/aircraft/%s" % file.trim_suffix(".remap")) as AircraftDef
		if base == null or base.role > AircraftDef.Role.BOMBER:
			continue
		var variants: Array[AircraftDef] = [base]
		for loadout: LoadoutDef in base.loadouts:
			variants.append(base.with_loadout(loadout.id))
		for variant: AircraftDef in variants:
			var full: AircraftDef = variant.duplicate() as AircraftDef
			full.max_speed *= 1.0 + 3.0 * economy.speed_gain
			full.max_turn_rate *= 1.0 + 3.0 * economy.turn_gain
			full.max_hp = roundi(full.max_hp * (1.0 + 3.0 * economy.hp_gain))
			full.power_scale *= 1.0 + 3.0 * economy.power_gain
			var bars: Dictionary[StringName, float] = HangarScreen.stat_values(full)
			for stat: StringName in bars:
				if not highest.has(stat) or bars[stat] > highest[stat]:
					highest[stat] = bars[stat]
	for stat: StringName in HangarScreen.STATS:
		# 1.0 would mean "cut off or just full"; a bar scale far above the best aircraft says nothing either.
		assert_float(highest[stat]).override_failure_message(stat).is_between(0.9, 0.9999)


func test_stat_values_order_the_roles() -> void:
	var fighter: Dictionary[StringName, float] = HangarScreen.stat_values(load(FIGHTER) as AircraftDef)
	var bomber: Dictionary[StringName, float] = HangarScreen.stat_values(load(BOMBER) as AircraftDef)
	var scout: Dictionary[StringName, float] = HangarScreen.stat_values(load(SCOUT) as AircraftDef)
	assert_float(scout[&"speed"]).is_greater(fighter[&"speed"])
	assert_float(fighter[&"speed"]).is_greater(bomber[&"speed"])
	assert_float(bomber[&"armor"]).is_greater(fighter[&"armor"])
	assert_float(bomber[&"ordnance"]).is_greater(fighter[&"ordnance"])
	assert_float(scout[&"radar"]).is_greater(bomber[&"radar"])
	for stat: StringName in HangarScreen.STATS:
		assert_float(fighter[stat]).is_between(0.0, 1.0)


func test_unlocks_survive_briefing_round_trip() -> void:
	var params: Dictionary = {
		HangarScreen.PARAMS_KEY: _mission(), AircraftUnlocks.UNLOCKS_KEY: ["blue_fighter_t2_test"]
	}
	var screen: HangarScreen = _hangar(params)
	assert_bool(screen.launch_params().has(AircraftUnlocks.UNLOCKS_KEY)).is_true()
	SceneRouter.current_params = screen.briefing_params()
	var briefing: BriefingScreen = (load(BRIEFING) as PackedScene).instantiate()
	add_child(briefing)
	auto_free(briefing)
	var returned: HangarScreen = _hangar(briefing.hangar_params())
	assert_bool(returned.select_aircraft(&"blue_fighter_t2_test")).is_true()


func test_campaign_purchases_reach_flight_without_touching_shared_content() -> void:
	var session: CampaignService = CampaignService.new()
	var result: MissionResult = MissionResult.new()
	result.mission_id = &"m00"
	result.credits = 1000
	assert_int(session.apply_mission_result(result)).is_equal(OK)
	var original: AircraftDef = load(FIGHTER)
	var speed: float = original.max_speed
	var hp: int = original.max_hp
	var path: String = WeaponMounts.WEAPON_PATH % original.primary_weapon_id
	var shared: WeaponDef = load(path)
	var baseline: float = shared.damage
	var hashes: Array = [FileAccess.get_sha256(FIGHTER), FileAccess.get_sha256(path)]
	var screen: HangarScreen = _hangar({HangarScreen.PARAMS_KEY: _mission(), CampaignService.PARAM: session})
	for track: String in EconomyDef.TRACKS:
		screen.upgrade_buttons[track].pressed.emit()
	var preview: AircraftDef = screen.effective_definition()
	assert_float(preview.max_speed).is_greater(speed)
	assert_int(preview.max_hp).is_greater(hp)
	# Three level-1 upgrades at 70 credits each (economy.tres, M7-10).
	assert_int(session.snapshot().credits).is_equal(790)
	SceneRouter.current_params = screen.launch_params()
	var sandbox: FlightSandbox = (load(MISSION_SCENE) as PackedScene).instantiate()
	sandbox.use_device_input = false
	add_child(sandbox)
	auto_free(sandbox)
	assert_float(sandbox.aircraft.definition.max_speed).is_equal(preview.max_speed)
	assert_int(sandbox.aircraft.definition.max_hp).is_equal(preview.max_hp)
	assert_float(sandbox.aircraft.primary_gun.weapon.damage).is_greater(baseline)
	assert_bool(DebugOverlay.report().contains(EconomyDef.summary(preview))).is_true()
	assert_float(original.max_speed).is_equal(speed)
	assert_int(original.max_hp).is_equal(hp)
	assert_float(shared.damage).is_equal(baseline)
	assert_array([FileAccess.get_sha256(FIGHTER), FileAccess.get_sha256(path)]).is_equal(hashes)


func test_loadout_changes_the_stores_under_the_preview() -> void:
	var screen: HangarScreen = _hangar({HangarScreen.PARAMS_KEY: _mission()})
	assert_int(screen.stores.visible_count()).is_equal(4)
	screen.select_loadout(&"fighter_t1_flares")
	assert_int(screen.stores.visible_count()).is_equal(2)
	assert_bool(screen.select_aircraft(&"blue_bomber_t1")).is_true()
	# The bombs are inside, behind the doors of the bay; the turret stands on the back.
	assert_int(screen.stores.visible_count()).is_equal(0)
	assert_int(screen.stores.turrets.size()).is_equal(1)
	assert_str(screen.weapons_text()).contains("×%d" % screen.effective_definition().secondary_ammo)


func test_recommended_aircraft_is_marked_and_selected_first() -> void:
	var screen: HangarScreen = _hangar({HangarScreen.PARAMS_KEY: "res://content/missions/m01/mission.tres"})
	assert_str(String(screen.recommended.id)).is_equal("blue_scout_t1")
	assert_object(screen.selected).is_same(screen.recommended)
	assert_int(screen.aircraft_buttons.size()).is_equal(9)
	assert_int(screen.find_children(HangarScreen.RECOMMENDED_MARK, "", true, false).size()).is_equal(1)
	assert_str(screen.weapons_text()).not_contains(tr(&"HANGAR_CAMERA_POD"))
	assert_bool(screen.select_aircraft(&"blue_fighter_t1")).is_true()
	assert_str(screen.weapons_text()).contains(tr(&"HANGAR_CAMERA_POD"))


func test_bomber_takes_front_guns_against_aircraft() -> void:
	var intercept: HangarScreen = _hangar({HangarScreen.PARAMS_KEY: "res://content/missions/m02/mission.tres"})
	assert_bool(intercept.select_aircraft(&"blue_bomber_t1")).is_true()
	assert_str(String(intercept.selected_loadout)).is_equal("bomber_t1_gunship")
	var strike: HangarScreen = _hangar({HangarScreen.PARAMS_KEY: "res://content/missions/m04/mission.tres"})
	assert_bool(strike.select_aircraft(&"blue_bomber_t1")).is_true()
	assert_str(String(strike.selected_loadout)).is_equal("bomber_t1_standard")


## The slim version tells figures of the prototype and what fires, instead of the short line (M8-101).
func test_the_slim_version_shows_the_figures_of_the_aircraft() -> void:
	SlimBuild.forces_new_flight = true
	var screen: HangarScreen = _hangar({HangarScreen.PARAMS_KEY: _mission()})
	assert_bool(screen.select_aircraft(&"blue_goshawk_t1")).is_true()
	var figures: FiguresList = screen.find_child("Figures", true, false)
	var texts: PackedStringArray = PackedStringArray()
	for child: Node in figures.get_children():
		texts.append((child as Label).text)
	for part: String in [
		"Supermarine Spitfire Mk IX",
		"670 km/h at 7000 m",
		"13\u00a0000 m",
		"700 km",
		"2 × 20 mm + 2 × 12.7 mm",
		"454 kg"
	]:
		assert_bool(texts.has(part)).override_failure_message("%s in %s" % [part, texts]).is_true()
	assert_str(texts[texts.size() - 1]).contains(tr("WEAPON_TWIN_CANNON"))
	TranslationServer.set_locale("pl")
	assert_str(FiguresList.guns_text(PackedVector2Array([Vector2(2.0, 12.7)]))).is_equal("2 × 12,7 mm")
	SlimBuild.forces_new_flight = false


func test_the_full_version_keeps_the_short_line() -> void:
	var screen: HangarScreen = _hangar({HangarScreen.PARAMS_KEY: _mission()})
	assert_object(screen.find_child("Figures", true, false)).is_null()
	assert_str(screen.weapons_text()).is_not_empty()
