# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Act II missions M06-M10 (M7-03): every mission validates on its Iron Valley map, the M06 convoy
## spawns lane-driven ConvoyVehicles and its primary counts trucks and wagons together across
## groups, and M10 completes once two of the three bridge spans are down. The full role runs live
## in tools/probe_mission_roles.tscn (PROBE_MISSION=res://content/missions/m06/mission.tres).
extends GdUnitTestSuite

const SCENE: String = "res://src/mission/mission_sandbox.tscn"
const MISSIONS: Array[String] = [
	"res://content/missions/m06/mission.tres",
	"res://content/missions/m07/mission.tres",
	"res://content/missions/m08/mission.tres",
	"res://content/missions/m09/mission.tres",
	"res://content/missions/m10/mission.tres",
]
const M06: String = "res://content/missions/m06/mission.tres"
const M10: String = "res://content/missions/m10/mission.tres"
const BOMBER: String = "res://content/aircraft/blue_bomber_t2.tres"
const DT: float = 1.0 / 60.0

var _sandbox: FlightSandbox
var _controller: MissionController
var _finished: Array[MissionResult] = []


func after_test() -> void:
	SceneRouter.current_params = {}
	_finished.clear()


func _load(mission_path: String) -> void:
	SceneRouter.current_params = {MissionController.PARAMS_KEY: mission_path, MissionController.AIRCRAFT_KEY: BOMBER}
	_sandbox = (load(SCENE) as PackedScene).instantiate()
	_sandbox.use_device_input = false
	add_child(_sandbox)
	auto_free(_sandbox)
	_controller = _sandbox.get_node(^"MissionController")
	_controller.director.set_physics_process(false)
	_controller.spawner.set_physics_process(false)
	_controller.mission_finished.connect(func(r: MissionResult) -> void: _finished.append(r))


func _tick(seconds: float) -> void:
	for i: int in maxi(roundi(seconds / DT), 1):
		_controller.spawner.advance(DT)
		_controller.director.tick(DT)


func _sites(group_id: StringName) -> Array[GroundSite]:
	var out: Array[GroundSite] = []
	for node: Node3D in _controller.spawner.active_units():
		var site: GroundSite = node as GroundSite
		if site != null and _controller.spawner.group_of(site) == group_id:
			out.append(site)
	return out


func _destroy(group_id: StringName) -> void:
	for site: GroundSite in _sites(group_id):
		site.health.apply_damage(DamageInfo.new(100000.0, DamageInfo.Type.EXPLOSIVE, Team.Faction.BLUE, null))
	_tick(0.1)


func test_act_two_missions_validate_and_belong_to_act_two() -> void:
	var campaign: CampaignDef = load("res://content/campaign/blue_campaign.tres")
	for path: String in MISSIONS:
		var mission: MissionDef = load(path)
		assert_array(Array(mission.validate())).override_failure_message(path).is_empty()
		assert_object(mission.map_scene).override_failure_message(path).is_not_null()
		var node: CampaignMissionDef = campaign.mission(mission.id)
		assert_object(node).override_failure_message(path).is_not_null()
		assert_int(node.act).is_equal(2)


func test_m06_convoy_vehicles_drive_their_lane() -> void:
	_load(M06)
	# Trucks leave the depot every 2.5 s.
	_tick(14.0)
	var trucks: Array[GroundSite] = _sites(&"trucks_a")
	assert_int(trucks.size()).is_equal(6)
	var truck: ConvoyVehicle = trucks[0] as ConvoyVehicle
	assert_object(truck).is_not_null()
	assert_object(truck.lane()).is_not_null()
	var start: float = truck.distance_m
	# Vehicles move in their own physics step; drive one second of it by hand.
	for i: int in 60:
		truck._physics_process(DT)
	assert_float(truck.distance_m).is_greater(start + 5.0)
	assert_bool(truck.combat_target.is_ground).is_true()
	assert_float(truck.combat_target.velocity.length()).is_greater(1.0)


func test_m06_primary_counts_trucks_and_wagons_together() -> void:
	_load(M06)
	_tick(14.0)
	_destroy(&"trucks_a")
	# Six trucks are not enough for the twelve kills the convoy objective needs.
	assert_int(_finished.size()).is_equal(0)
	# The train's eight wagons couple up every 1.4 s from 40 s on.
	_tick(40.0)
	assert_int(_sites(&"train").size()).is_equal(8)
	_destroy(&"train")
	assert_int(_finished.size()).is_equal(1)
	assert_bool(_finished[0].succeeded()).is_true()


func test_m10_two_of_three_bridge_spans_win() -> void:
	_load(M10)
	_tick(0.5)
	assert_int(_sites(&"span_1").size()).is_equal(1)
	assert_int(_sites(&"span_3").size()).is_equal(1)
	_destroy(&"span_1")
	assert_int(_finished.size()).is_equal(0)
	_destroy(&"span_3")
	assert_int(_finished.size()).is_equal(1)
	assert_bool(_finished[0].succeeded()).is_true()
