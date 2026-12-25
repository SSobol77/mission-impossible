# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Mission M02 "Morning Raid" (M3-10): AI bomber waves with escorts fly to the town; the primary
## fails when three bombers have reached it and completes when every bomber is shot down.
extends GdUnitTestSuite

const SCENE: String = "res://src/mission/mission_sandbox.tscn"
const M02: String = "res://content/missions/m02/mission.tres"
const DT: float = 1.0 / 60.0

var _sandbox: FlightSandbox
var _controller: MissionController


func after_test() -> void:
	SceneRouter.current_params = {}


func _load() -> void:
	SceneRouter.current_params = {MissionController.PARAMS_KEY: M02}
	_sandbox = (load(SCENE) as PackedScene).instantiate()
	_sandbox.use_device_input = false
	add_child(_sandbox)
	auto_free(_sandbox)
	_controller = _sandbox.get_node(^"MissionController")
	_controller.director.set_physics_process(false)
	_controller.spawner.set_physics_process(false)


func _tick(seconds: float) -> void:
	for i: int in maxi(roundi(seconds / DT), 1):
		_controller.spawner.advance(DT)
		_controller.director.tick(DT)


func _bombers() -> Array[Aircraft]:
	var out: Array[Aircraft] = []
	for unit: Node3D in _controller.spawner.active_units():
		var aircraft: Aircraft = unit as Aircraft
		if aircraft != null and aircraft.definition.id == &"red_bomber_t1" and not aircraft.health.is_dead():
			out.append(aircraft)
	return out


func _kill(aircraft: Aircraft) -> void:
	aircraft.health.apply_damage(DamageInfo.new(100000.0, DamageInfo.Type.EXPLOSIVE, Team.Faction.BLUE, null))


func test_content_is_valid_and_bombers_head_for_the_town() -> void:
	var mission: MissionDef = load(M02)
	assert_array(Array(mission.validate())).is_empty()
	var primary: DestroyTargetsDef = mission.objectives_with_role(ObjectiveDef.Role.PRIMARY)[0] as DestroyTargetsDef
	assert_str(String(primary.fail_area_marker)).is_equal("area_town")
	assert_int(primary.fail_count).is_equal(3)
	_load()
	var town: Node3D = _controller.spawner.marker(&"area_town") as Node3D
	var bombers: Array[Aircraft] = _bombers()
	# The first bomber spawns at start; the others follow every 22 s.
	assert_int(bombers.size()).is_equal(1)
	var ai: AiInputSource = bombers[0].input_source as AiInputSource
	assert_vector(ai.patrol_center).is_equal_approx(
		Vector2(town.global_position.x, town.global_position.z), Vector2(0.01, 0.01)
	)
	_tick(45.0)
	assert_int(_bombers().size()).is_equal(3)


func test_three_bombers_over_the_town_fail_the_mission() -> void:
	_load()
	_tick(45.0)
	var town: Node3D = _controller.spawner.marker(&"area_town") as Node3D
	var over: Vector2 = Vector2(town.global_position.x, town.global_position.z)
	var runtime: ObjectiveRuntime = _controller.director.objective_runtime(&"intercept")
	var bombers: Array[Aircraft] = _bombers()
	bombers[0].place(over, 0.0, AltitudeBand.Band.MID)
	_tick(DT)
	# A bomber shot down over the town still counts as a breach.
	_kill(bombers[0])
	bombers[1].place(over, 0.0, AltitudeBand.Band.MID)
	_tick(DT)
	assert_int(runtime.breached).is_equal(2)
	assert_str(MissionHud.objective_line(runtime, "Bombers")).contains("2/3")
	assert_int(_controller.director.phase).is_equal(MissionDirector.Phase.RUNNING)
	bombers[2].place(over, 0.0, AltitudeBand.Band.MID)
	_tick(DT)
	assert_int(runtime.state).is_equal(ObjectiveDef.State.FAILED)
	assert_int(_controller.director.phase).is_equal(MissionDirector.Phase.FINISHED)
	assert_bool(_controller.director.result.succeeded()).is_false()


func test_shooting_down_every_bomber_completes_the_primary() -> void:
	_load()
	var runtime: ObjectiveRuntime = _controller.director.objective_runtime(&"intercept")
	for wave: int in 6:
		for bomber: Aircraft in _bombers():
			_kill(bomber)
		_tick(22.0)
	assert_int(runtime.breached).is_equal(0)
	assert_int(runtime.state).is_equal(ObjectiveDef.State.COMPLETED)
	assert_int(_controller.director.phase).is_equal(MissionDirector.Phase.FINISHED)
	assert_bool(_controller.director.result.succeeded()).is_true()
