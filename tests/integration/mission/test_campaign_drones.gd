# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Drones in campaign missions (M7-12): the M4-11 drones each fly in at least one campaign mission.
## Every drone group spawns on its delay with its team and count, Hornets fly the drone pilot and the
## other drones the AI, and the mission announces them with a localised message at the same time.
extends GdUnitTestSuite

const SCENE: String = "res://src/mission/mission_sandbox.tscn"
const FIGHTER: String = "res://content/aircraft/blue_fighter_t3.tres"
const DT: float = 1.0 / 60.0

## mission, group id, drone id, count, team, delay (s), message key
const CASES: Array[Array] = [
	[
		"res://content/missions/m12/mission.tres",
		&"hornets",
		&"red_hornet",
		3,
		Team.Faction.RED,
		160.0,
		&"MSG_M12_HORNETS"
	],
	["res://content/missions/m13/mission.tres", &"jammer", &"red_static", 1, Team.Faction.RED, 40.0, &"MSG_M13_JAMMER"],
	[
		"res://content/missions/m17/mission.tres",
		&"recon_quad",
		&"blue_recon_quad",
		1,
		Team.Faction.BLUE,
		0.0,
		&"MSG_M17_RECON"
	],
	[
		"res://content/missions/m18/mission.tres",
		&"hornets",
		&"red_hornet",
		4,
		Team.Faction.RED,
		225.0,
		&"MSG_M18_HORNETS"
	],
]

var _sandbox: FlightSandbox
var _controller: MissionController


func after_test() -> void:
	SceneRouter.current_params = {}
	GameClock.set_paused(false)


func _load(mission_path: String) -> void:
	SceneRouter.current_params = {MissionController.PARAMS_KEY: mission_path, MissionController.AIRCRAFT_KEY: FIGHTER}
	_sandbox = (load(SCENE) as PackedScene).instantiate()
	_sandbox.use_device_input = false
	add_child(_sandbox)
	auto_free(_sandbox)
	_controller = _sandbox.get_node(^"MissionController")
	_controller.director.set_physics_process(false)
	_controller.spawner.set_physics_process(false)
	if _controller.aircraft_swap != null:
		_controller.aircraft_swap.set_physics_process(false)


func _tick(seconds: float) -> void:
	for i: int in maxi(roundi(seconds / DT), 1):
		_controller.spawner.advance(DT)
		_controller.director.tick(DT)


func _units(group_id: StringName) -> Array[Aircraft]:
	var out: Array[Aircraft] = []
	for node: Node3D in _controller.spawner.active_units():
		if _controller.spawner.group_of(node) == group_id:
			out.append(node as Aircraft)
	return out


func _group(mission: MissionDef, group_id: StringName) -> SpawnGroupDef:
	for group: SpawnGroupDef in mission.spawn_groups:
		if group.id == group_id:
			return group
	return null


func test_every_drone_kind_flies_in_a_campaign_mission() -> void:
	var kinds: Dictionary[int, bool] = {}
	for case: Array in CASES:
		var path: String = case[0]
		var group_id: StringName = case[1]
		var mission: MissionDef = load(path) as MissionDef
		var group: SpawnGroupDef = _group(mission, group_id)
		assert_object(group).override_failure_message("%s lacks %s" % [path, group_id]).is_not_null()
		var def: AircraftDef = group.unit as AircraftDef
		assert_bool(def.is_drone).is_true()
		kinds[def.drone.kind] = true
	assert_bool(kinds.has(DroneDef.Kind.HORNET)).is_true()
	assert_bool(kinds.has(DroneDef.Kind.JAMMER)).is_true()
	assert_bool(kinds.has(DroneDef.Kind.RECON)).is_true()


func test_drone_groups_spawn_on_their_delay_with_team_count_and_pilot() -> void:
	for case: Array in CASES:
		var path: String = case[0]
		var group_id: StringName = case[1]
		var drone_id: StringName = case[2]
		var count: int = case[3]
		var team: Team.Faction = case[4]
		var delay: float = case[5]
		_load(path)
		if delay > 1.0:
			_tick(delay - 1.0)
			assert_int(_units(group_id).size()).override_failure_message("%s early" % path).is_equal(0)
		_tick(2.0 + count * 1.0)
		var drones: Array[Aircraft] = _units(group_id)
		assert_int(drones.size()).override_failure_message("%s %s" % [path, group_id]).is_equal(count)
		for drone: Aircraft in drones:
			assert_str(String(drone.definition.id)).is_equal(String(drone_id))
			assert_int(drone.definition.team).is_equal(team)
			assert_int(drone.health.team).is_equal(team)
			if drone.definition.drone.kind == DroneDef.Kind.HORNET:
				assert_object(drone.input_source).is_instanceof(DroneInputSource)
			else:
				assert_object(drone.input_source).is_instanceof(AiInputSource)
		_sandbox.queue_free()
		await await_idle_frame()


func test_each_drone_arrival_has_a_localised_message_on_time() -> void:
	for case: Array in CASES:
		var path: String = case[0]
		var delay: float = case[5]
		var key: StringName = case[6]
		var mission: MissionDef = load(path) as MissionDef
		var found: bool = false
		for trigger: TriggerDef in mission.triggers:
			for action: TriggerActionDef in trigger.actions:
				var message: ShowMessageActionDef = action as ShowMessageActionDef
				if message == null or message.text_key != key:
					continue
				found = true
				var time: TimeConditionDef = trigger.conditions[0] as TimeConditionDef
				assert_object(time).is_not_null()
				assert_float(time.after_s).is_greater_equal(delay)
				assert_float(time.after_s).is_less_equal(delay + 10.0)
		assert_bool(found).override_failure_message("%s has no %s message" % [path, key]).is_true()
		assert_str(TranslationServer.translate(key)).is_not_equal(String(key))
