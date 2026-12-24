# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Ground battle inside a mission (M4-04): `MissionDef.ground_battle` runs on the map's lanes, its
## units are combat targets of the mission's projectile pool and are drawn by the view.
extends GdUnitTestSuite

const SCENE: String = "res://src/mission/mission_sandbox.tscn"
const TEMPLATE: String = "res://content/missions/_template/mission.tres"
const BATTLE: String = "res://content/ground/battle_standard.tres"
const LANE: StringName = &"lane_red_road"
const DT: float = 1.0 / 60.0


func after_test() -> void:
	SceneRouter.current_params = {}


func _mission(lanes: Array[StringName]) -> MissionDef:
	var mission: MissionDef = (load(TEMPLATE) as MissionDef).duplicate()
	mission.ground_battle = load(BATTLE)
	mission.ground_lanes = lanes
	return mission


func test_mission_runs_the_ground_battle_on_its_lanes() -> void:
	SceneRouter.current_params = {MissionController.PARAMS_KEY: _mission([LANE])}
	var sandbox: FlightSandbox = (load(SCENE) as PackedScene).instantiate()
	sandbox.use_device_input = false
	add_child(sandbox)
	auto_free(sandbox)
	var controller: MissionController = sandbox.get_node(^"MissionController")
	var battle: GroundBattle = controller.ground_battle
	assert_object(battle).is_not_null()
	assert_int(battle.lane_count()).is_equal(1)
	assert_bool(battle.autostep).is_true()
	var units: int = battle.unit_count(Team.Faction.BLUE) + battle.unit_count(Team.Faction.RED)
	assert_int(units).is_greater(0)
	for slot: int in battle.active_slots():
		assert_bool(sandbox.projectile_pool.targets().has(battle.slot_combat_target(slot))).is_true()
	battle.autostep = false
	for _i: int in 600:
		battle.step(DT)
	assert_float(battle.elapsed_s).is_equal_approx(10.0, 0.06)
	controller.ground_view.refresh(1.0, Vector3.INF)
	assert_int(controller.ground_view.drawn_count).is_equal(battle.active_slots().size())


func test_mission_without_lanes_is_invalid() -> void:
	var mission: MissionDef = _mission([])
	assert_str(", ".join(mission.validate())).contains("ground_lanes")
	assert_array(_mission([LANE]).referenced_markers()).contains([LANE])
