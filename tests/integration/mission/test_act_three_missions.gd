# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Act III missions M11-M15 (M7-04): every mission validates on its Ash Coast map, the M11 SAM locks
## fast only while its radar lives, M14 patrol boats sail their sea lane at sea level and sinking the
## four ships wins, and the M15 escort fails once two of the three bombers are down. The full role
## runs live in tools/probe_mission_roles.tscn (PROBE_MISSION=res://content/missions/m12/mission.tres).
extends GdUnitTestSuite

const SCENE: String = "res://src/mission/mission_sandbox.tscn"
const MISSIONS: Array[String] = [
	"res://content/missions/m11/mission.tres",
	"res://content/missions/m12/mission.tres",
	"res://content/missions/m13/mission.tres",
	"res://content/missions/m14/mission.tres",
	"res://content/missions/m15/mission.tres",
]
const M11: String = "res://content/missions/m11/mission.tres"
const M14: String = "res://content/missions/m14/mission.tres"
const M15: String = "res://content/missions/m15/mission.tres"
const BOMBER: String = "res://content/aircraft/blue_bomber_t2.tres"
const FIGHTER: String = "res://content/aircraft/blue_fighter_t3.tres"
const DT: float = 1.0 / 60.0

var _sandbox: FlightSandbox
var _controller: MissionController
var _finished: Array[MissionResult] = []


func after_test() -> void:
	SceneRouter.current_params = {}
	_finished.clear()


func _load(mission_path: String, aircraft_path: String) -> void:
	SceneRouter.current_params = {
		MissionController.PARAMS_KEY: mission_path, MissionController.AIRCRAFT_KEY: aircraft_path
	}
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


func _units(group_id: StringName) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for node: Node3D in _controller.spawner.active_units():
		if _controller.spawner.group_of(node) == group_id:
			out.append(node)
	return out


## Kills up to `count` living units of the group (all with -1); `source` must be the other team.
func _destroy(group_id: StringName, count: int = -1, source: Team.Faction = Team.Faction.BLUE) -> void:
	var killed: int = 0
	for node: Node3D in _units(group_id):
		if count >= 0 and killed >= count:
			break
		var health: Health = (node as GroundSite).health if node is GroundSite else (node as Aircraft).health
		if health.is_dead():
			continue
		health.apply_damage(DamageInfo.new(100000.0, DamageInfo.Type.EXPLOSIVE, source, null))
		killed += 1
	_tick(0.1)


func test_act_three_missions_validate_and_belong_to_act_three() -> void:
	var campaign: CampaignDef = load("res://content/campaign/blue_campaign.tres")
	for path: String in MISSIONS:
		var mission: MissionDef = load(path)
		assert_array(Array(mission.validate())).override_failure_message(path).is_empty()
		assert_object(mission.map_scene).override_failure_message(path).is_not_null()
		var node: CampaignMissionDef = campaign.mission(mission.id)
		assert_object(node).override_failure_message(path).is_not_null()
		assert_int(node.act).is_equal(3)


func test_m11_sam_locks_slowly_once_its_radar_is_down() -> void:
	_load(M11, "res://content/aircraft/blue_scout_t3.tres")
	_tick(0.5)
	var sams: Array[Node3D] = _units(&"sam_cape")
	assert_int(sams.size()).is_equal(1)
	var sam: SamSite = sams[0] as SamSite
	assert_bool(sam.has_radar()).is_true()
	assert_float(sam.current_lock_time()).is_equal(sam.definition.lock_time_s)
	_destroy(&"radar_cape")
	assert_bool(sam.has_radar()).is_false()
	assert_float(sam.current_lock_time()).is_equal(sam.definition.lock_time_without_radar_s)
	assert_float(sam.current_lock_time()).is_greater(sam.definition.lock_time_s)


func test_m14_patrol_boats_sail_their_sea_lane() -> void:
	_load(M14, BOMBER)
	# Boats leave the harbour from 20 s on, one every 6 s.
	_tick(28.0)
	var boats: Array[Node3D] = _units(&"patrol_boats")
	assert_int(boats.size()).is_equal(2)
	var boat: ConvoyVehicle = boats[0] as ConvoyVehicle
	assert_object(boat).is_not_null()
	assert_object(boat.lane()).is_not_null()
	var start: float = boat.distance_m
	for i: int in 60:
		boat._physics_process(DT)
	assert_float(boat.distance_m).is_greater(start + 3.0)
	# The lane lies on the water: the hull floats at sea level, not on the sea floor.
	assert_float(boat.global_position.y).is_between(-0.5, 0.5)


func test_m14_sinking_the_four_ships_wins() -> void:
	_load(M14, BOMBER)
	_tick(0.5)
	for k: int in 3:
		_destroy(StringName("ship_%d" % (k + 1)))
	assert_int(_finished.size()).is_equal(0)
	_destroy(&"ship_4")
	assert_int(_finished.size()).is_equal(1)
	assert_bool(_finished[0].succeeded()).is_true()


func test_m15_fighters_wait_on_the_bomber_track_and_hunt_the_bombers() -> void:
	# M8-62: before, the mission was won 7 times of 16 without a shot and 9 of 16 with the player.
	var hunters: int = 0
	for group: SpawnGroupDef in (load(M15) as MissionDef).spawn_groups:
		if group.is_aircraft() and group.team == Team.Faction.RED:
			assert_str(String(group.hunts_group)).is_equal("blue_bombers")
			assert_str(String(group.patrol_marker)).is_equal("area_intercept")
			hunters += group.count
	assert_int(hunters).is_equal(4)


func test_m15_escort_fails_when_two_bombers_are_lost() -> void:
	_load(M15, FIGHTER)
	# The bombers take off at 20 s, one every 2 s.
	_tick(25.0)
	assert_int(_units(&"blue_bombers").size()).is_equal(3)
	_destroy(&"blue_bombers", 1, Team.Faction.RED)
	assert_int(_finished.size()).is_equal(0)
	_destroy(&"blue_bombers", 1, Team.Faction.RED)
	assert_int(_finished.size()).is_equal(1)
	assert_bool(_finished[0].succeeded()).is_false()
