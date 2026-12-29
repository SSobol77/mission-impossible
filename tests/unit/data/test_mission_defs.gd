# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

const TEMPLATE: String = "res://content/missions/_template/mission.tres"
const BLUE: String = "res://content/aircraft/blue_fighter_t1.tres"
const RED: String = "res://content/aircraft/red_fighter_t1.tres"
const AI: String = "res://content/ai/fighter_pilot.tres"
const MAP: String = "res://content/missions/test_flight/map.tscn"


func _objective(kind: GDScript, objective_id: StringName, role: ObjectiveDef.Role) -> ObjectiveDef:
	var o: ObjectiveDef = kind.new()
	o.id = objective_id
	o.role = role
	o.title_key = StringName("OBJ_" + String(objective_id).to_upper())
	return o


## Smallest valid mission: primary SurviveFor, bonus ReachArea, one group, one trigger.
func _minimal() -> MissionDef:
	var m: MissionDef = MissionDef.new()
	m.id = &"m_test"
	m.title_key = &"MISSION_TEST_TITLE"
	m.briefing_key = &"MISSION_TEST_BRIEFING"
	m.map_scene = load(MAP)
	m.mission_seed = 7
	var blue: AircraftDef = load(BLUE)
	m.allowed_aircraft = [blue]
	m.objectives = [
		_objective(SurviveForDef, &"survive", ObjectiveDef.Role.PRIMARY),
		_objective(ReachAreaDef, &"reach", ObjectiveDef.Role.BONUS),
	]
	(m.objectives[1] as ReachAreaDef).area_marker = &"area_a"
	var group: SpawnGroupDef = SpawnGroupDef.new()
	group.id = &"reds"
	group.unit = load(RED)
	group.ai_profile = load(AI)
	group.spawn_marker = &"spawn_red"
	m.spawn_groups = [group]
	var trigger: TriggerDef = TriggerDef.new()
	trigger.id = &"t1"
	var condition: TimeConditionDef = TimeConditionDef.new()
	condition.after_s = 10.0
	var action: SpawnGroupActionDef = SpawnGroupActionDef.new()
	action.group_id = &"reds"
	trigger.conditions = [condition]
	trigger.actions = [action]
	m.triggers = [trigger]
	m.rewards = RewardDef.new()
	return m


func _has_error(errors: PackedStringArray, fragment: String) -> bool:
	for e: String in errors:
		if e.contains(fragment):
			return true
	return false


func test_template_mission_loads_headless_and_is_valid() -> void:
	var m: MissionDef = load(TEMPLATE)
	assert_object(m).is_not_null()
	assert_array(Array(m.validate())).is_empty()
	assert_int(m.objectives.size()).is_equal(3)
	assert_object(m.primary_objective()).is_instanceof(DestroyTargetsDef)
	assert_object(m.objective(&"reach_waypoint")).is_instanceof(ReachAreaDef)
	assert_object(m.objective(&"no_losses")).is_instanceof(SurviveForDef)
	assert_object(m.trigger(&"second_wave").conditions[0]).is_instanceof(TimeConditionDef)
	assert_object(m.trigger(&"second_wave").actions[1]).is_instanceof(ShowMessageActionDef)
	assert_object(m.trigger(&"clouds_at_waypoint").actions[0]).is_instanceof(SetWeatherActionDef)
	assert_bool(m.spawn_group(&"red_aa").is_ground_unit()).is_true()
	assert_bool(m.spawn_group(&"red_wave_1").is_aircraft()).is_true()
	assert_object(m.map_scene).is_not_null()
	assert_array(m.referenced_markers()).contains_exactly(
		[&"aa_site_north", &"area_waypoint", &"spawn_red_east", &"spawn_red_north"]
	)


func test_minimal_mission_is_valid() -> void:
	assert_array(Array(_minimal().validate())).is_empty()


func test_rule1_objective_roles() -> void:
	var m: MissionDef = _minimal()
	m.objectives.append(_objective(SurviveForDef, &"p2", ObjectiveDef.Role.PRIMARY))
	assert_bool(_has_error(m.validate(), "exactly one primary")).is_true()
	m = _minimal()
	m.objectives.remove_at(1)
	assert_bool(_has_error(m.validate(), "exactly one bonus")).is_true()
	m = _minimal()
	for i: int in 3:
		m.objectives.append(_objective(SurviveForDef, StringName("s%d" % i), ObjectiveDef.Role.SECONDARY))
	assert_bool(_has_error(m.validate(), "at most 2 secondary")).is_true()
	m = _minimal()
	m.objectives[0].active_at_start = false
	assert_bool(_has_error(m.validate(), "primary objective must be active")).is_true()


func test_rule3_references_must_exist() -> void:
	var m: MissionDef = _minimal()
	(m.triggers[0].actions[0] as SpawnGroupActionDef).group_id = &"ghosts"
	assert_bool(_has_error(m.validate(), "missing spawn group 'ghosts'")).is_true()
	m = _minimal()
	var activate: ActivateObjectiveActionDef = ActivateObjectiveActionDef.new()
	activate.objective_id = &"nope"
	m.triggers[0].actions.append(activate)
	assert_bool(_has_error(m.validate(), "missing objective 'nope'")).is_true()
	m = _minimal()
	var state: ObjectiveStateConditionDef = ObjectiveStateConditionDef.new()
	state.objective_id = &"nope"
	m.triggers[0].conditions.append(state)
	assert_bool(_has_error(m.validate(), "missing objective 'nope'")).is_true()
	m = _minimal()
	var destroy: DestroyTargetsDef = _objective(DestroyTargetsDef, &"kill", ObjectiveDef.Role.SECONDARY)
	destroy.target_group = &"ghosts"
	m.objectives.append(destroy)
	assert_bool(_has_error(m.validate(), "objective 'kill' references missing spawn group 'ghosts'")).is_true()


func test_rule4_aircraft_and_seed() -> void:
	var m: MissionDef = _minimal()
	m.allowed_aircraft.clear()
	m.mission_seed = 0
	var errors: PackedStringArray = m.validate()
	assert_bool(_has_error(errors, "allowed_aircraft must not be empty")).is_true()
	assert_bool(_has_error(errors, "mission_seed must not be 0")).is_true()
	m = _minimal()
	var red: AircraftDef = load(RED)
	m.allowed_aircraft.append(red)
	assert_bool(_has_error(m.validate(), "is not Blue")).is_true()


func test_rule2_markers_against_map() -> void:
	var m: MissionDef = _minimal()
	var ids: Array[StringName] = [&"spawn_red"]
	var errors: PackedStringArray = m.validate_markers(ids)
	assert_int(errors.size()).is_equal(1)
	assert_str(errors[0]).contains("area_a")
	ids.append(&"area_a")
	assert_array(Array(m.validate_markers(ids))).is_empty()


func test_duplicate_ids_and_empty_slots() -> void:
	var m: MissionDef = _minimal()
	m.spawn_groups.append(m.spawn_groups[0].duplicate())
	m.triggers.append(null)
	var errors: PackedStringArray = m.validate()
	assert_bool(_has_error(errors, "duplicate spawn group id 'reds'")).is_true()
	assert_bool(_has_error(errors, "triggers has an empty slot")).is_true()


func test_every_objective_kind_reports_missing_fields() -> void:
	var expectations: Dictionary[GDScript, String] = {
		DestroyTargetsDef: "needs target_markers or target_group",
		ReconTargetsDef: "needs at least one target marker",
		ProtectAssetDef: "needs asset_markers or asset_group",
		ReachAreaDef: "area_marker must not be empty",
		EscortUnitDef: "escort_group must not be empty",
	}
	for kind: GDScript in expectations:
		var o: ObjectiveDef = _objective(kind, &"x", ObjectiveDef.Role.SECONDARY)
		assert_bool(_has_error(o.validate(), expectations[kind])).override_failure_message(o.kind_name()).is_true()
	var survive: SurviveForDef = _objective(SurviveForDef, &"s", ObjectiveDef.Role.PRIMARY)
	assert_array(Array(survive.validate())).is_empty()
	survive.duration_s = 0.0
	assert_bool(_has_error(survive.validate(), "duration_s must be > 0")).is_true()
	var unnamed: SurviveForDef = SurviveForDef.new()
	assert_bool(_has_error(unnamed.validate(), "id must not be empty")).is_true()


func test_objective_and_trigger_references() -> void:
	var escort: EscortUnitDef = EscortUnitDef.new()
	escort.escort_group = &"bombers"
	escort.destination_marker = &"target_area"
	assert_array(escort.referenced_groups()).contains_exactly([&"bombers"])
	assert_array(escort.referenced_markers()).contains_exactly([&"target_area"])
	var protect: ProtectAssetDef = ProtectAssetDef.new()
	protect.asset_markers = [&"hq", &"radar"]
	protect.min_survivors = 3
	protect.id = &"p"
	protect.title_key = &"K"
	assert_bool(_has_error(protect.validate(), "min_survivors 3 exceeds 2 assets")).is_true()
	var trigger: TriggerDef = TriggerDef.new()
	assert_bool(_has_error(trigger.validate(), "needs at least one condition")).is_true()
	assert_bool(_has_error(trigger.validate(), "needs at least one action")).is_true()


func test_unit_count_comparison() -> void:
	var c: UnitCountConditionDef = UnitCountConditionDef.new()
	c.count = 2
	assert_bool(c.holds(2)).is_true()
	assert_bool(c.holds(3)).is_false()
	c.compare = UnitCountConditionDef.Compare.AT_LEAST
	assert_bool(c.holds(1)).is_false()
	assert_bool(c.holds(5)).is_true()
	c.compare = UnitCountConditionDef.Compare.EXACTLY
	assert_bool(c.holds(2)).is_true()
	assert_bool(c.holds(1)).is_false()


func test_spawn_group_rules() -> void:
	var g: SpawnGroupDef = SpawnGroupDef.new()
	g.id = &"g"
	g.spawn_marker = &"m"
	g.unit = RewardDef.new()
	assert_bool(_has_error(g.validate(), "must be an AircraftDef or GroundUnitDef")).is_true()
	g.unit = load(RED)
	assert_bool(_has_error(g.validate(), "need an ai_profile")).is_true()
	g.ai_profile = load(AI)
	assert_array(Array(g.validate())).is_empty()
	# The group's team must match the unit definition's team (red fighter in a blue group).
	g.team = Team.Faction.BLUE
	assert_bool(_has_error(g.validate(), "team must match the unit's team (RED)")).is_true()


func test_hunted_group_must_exist_and_be_another_one() -> void:
	var mission: MissionDef = (load("res://content/missions/m05/mission.tres") as MissionDef).duplicate(true)
	var hunter: SpawnGroupDef = null
	for group: SpawnGroupDef in mission.spawn_groups:
		if group.hunts_group != &"":
			hunter = group
	assert_object(hunter).is_not_null()
	assert_bool(_has_error(mission.validate(), "hunts_group")).is_false()
	hunter.hunts_group = &"nobody"
	assert_bool(_has_error(mission.validate(), "unknown hunts_group")).is_true()
	hunter.hunts_group = hunter.id
	assert_bool(_has_error(mission.validate(), "hunts_group is for aircraft")).is_true()


func test_rewards() -> void:
	var r: RewardDef = RewardDef.new()
	r.base_credits = 100
	r.per_star_credits = 50
	r.per_kill_credits = 5
	assert_int(r.credits_for(3, 4)).is_equal(270)
	assert_int(r.credits_for(9, -1)).is_equal(250)
	r.sectors_flipped = [&"a", &"b", &"c"]
	assert_bool(_has_error(r.validate(), "at most 2 sectors")).is_true()


func test_round_trip_keeps_polymorphic_types() -> void:
	var m: MissionDef = _minimal()
	var path: String = "user://test_mission_roundtrip.tres"
	assert_int(ResourceSaver.save(m, path)).is_equal(OK)
	var loaded: MissionDef = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	assert_object(loaded.objectives[0]).is_instanceof(SurviveForDef)
	assert_object(loaded.objectives[1]).is_instanceof(ReachAreaDef)
	assert_str(String((loaded.objectives[1] as ReachAreaDef).area_marker)).is_equal("area_a")
	assert_object(loaded.triggers[0].conditions[0]).is_instanceof(TimeConditionDef)
	assert_object(loaded.triggers[0].actions[0]).is_instanceof(SpawnGroupActionDef)
	assert_array(Array(loaded.validate())).is_empty()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_reward_unlocks_must_name_aircraft() -> void:
	var rewards: RewardDef = RewardDef.new()
	rewards.unlocks = [&"blue_scout_t2"]
	assert_array(Array(rewards.validate())).is_empty()
	rewards.unlocks = [&"blue_scout_t2", &"blue_fighter_t2", &"blue_bomber_t2", &"blue_scout_t3"]
	assert_str(" | ".join(rewards.validate())).contains("at most 3 aircraft")
	rewards.unlocks = [&"no_such_aircraft"]
	assert_str(" | ".join(rewards.validate())).contains("unknown aircraft no_such_aircraft")
