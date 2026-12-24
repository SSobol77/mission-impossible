# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Building blocks of the mission smoke-test harness (M3-11, tools/smoke_missions.gd): mission
## discovery, intent recording and sequential replay, and the gameplay state hash.
## The full record/replay run over every mission is a CI step (`tools/smoke_missions.tscn`).
extends GdUnitTestSuite

const SCENE: String = "res://src/mission/mission_sandbox.tscn"
const TEMPLATE: String = "res://content/missions/_template/mission.tres"


class FixedSource:
	extends InputSource

	var steer_x: float = 0.0

	func poll(tick: int) -> ControlIntent:
		var intent: ControlIntent = ControlIntent.neutral()
		intent.steer = Vector2(steer_x, 0.0)
		intent.fire_primary = tick % 2 == 0
		return intent


func after_test() -> void:
	SceneRouter.current_params = {}


func _mission(path: String = TEMPLATE) -> FlightSandbox:
	SceneRouter.current_params = {MissionController.PARAMS_KEY: path}
	var sandbox: FlightSandbox = (load(SCENE) as PackedScene).instantiate()
	sandbox.use_device_input = false
	add_child(sandbox)
	auto_free(sandbox)
	return sandbox


func test_discovers_every_mission_with_a_mission_resource() -> void:
	var missions: PackedStringArray = MissionSmokeHarness.discover_missions("res://content/missions")
	assert_array(Array(missions)).contains([TEMPLATE])
	for path: String in missions:
		assert_str(path).ends_with("/mission.tres")
		assert_bool(ResourceLoader.exists(path)).is_true()
	# test_flight is a dogfight arena without a mission.tres.
	assert_array(Array(missions)).not_contains(["res://content/missions/test_flight/mission.tres"])


func test_recording_source_keeps_copies_in_poll_order() -> void:
	var inner: FixedSource = FixedSource.new()
	inner.steer_x = 0.5
	var recorder: MissionSmokeHarness.RecordingSource = MissionSmokeHarness.RecordingSource.new(inner)
	var first: ControlIntent = recorder.poll(0)
	recorder.poll(1)
	first.steer = Vector2(-1.0, 0.0)
	var intents: Array[ControlIntent] = recorder.intents
	assert_int(intents.size()).is_equal(2)
	assert_float(intents[0].steer.x).is_equal_approx(0.5, 0.0001)
	assert_bool(intents[0].fire_primary).is_true()
	assert_bool(intents[1].fire_primary).is_false()


func test_sequential_replay_ignores_tick_and_ends_neutral() -> void:
	var a: ControlIntent = ControlIntent.neutral()
	a.steer = Vector2(0.25, 0.0)
	var b: ControlIntent = ControlIntent.neutral()
	b.fire_primary = true
	var replay: InputSource = MissionSmokeHarness.SequentialReplaySource.new([a, b] as Array[ControlIntent])
	# The aircraft tick restarts at 0 after a respawn; the replay must not.
	assert_float(replay.poll(0).steer.x).is_equal_approx(0.25, 0.0001)
	assert_bool(replay.poll(0).fire_primary).is_true()
	assert_bool(replay.poll(0).equals(ControlIntent.neutral())).is_true()


func test_sequential_replay_perturbs_only_the_requested_poll() -> void:
	var intents: Array[ControlIntent] = []
	for i: int in 3:
		var intent: ControlIntent = ControlIntent.neutral()
		intent.steer = Vector2(0.3, 0.0)
		intents.append(intent)
	var replay: InputSource = MissionSmokeHarness.SequentialReplaySource.new(intents, 1)
	assert_float(replay.poll(0).steer.x).is_equal_approx(0.3, 0.0001)
	assert_float(replay.poll(0).steer.x).is_equal_approx(-1.0, 0.0001)
	assert_float(replay.poll(0).steer.x).is_equal_approx(0.3, 0.0001)


func test_state_hash_is_stable_and_sensitive_to_gameplay_state() -> void:
	var sandbox: FlightSandbox = _mission()
	var controller: MissionController = sandbox.get_node(^"MissionController")
	var first: String = MissionSmokeHarness.state_hash(sandbox, controller)
	assert_int(first.length()).is_equal(64)
	assert_str(MissionSmokeHarness.state_hash(sandbox, controller)).is_equal(first)
	sandbox.aircraft.flight.position.x += 0.05
	assert_str(MissionSmokeHarness.state_hash(sandbox, controller)).is_not_equal(first)
	sandbox.aircraft.flight.position.x -= 0.05
	controller.director.tick(1.0 / 60.0)
	assert_str(MissionSmokeHarness.state_hash(sandbox, controller)).is_not_equal(first)


func test_fresh_missions_with_the_same_seed_hash_equal() -> void:
	var one: FlightSandbox = _mission()
	var one_controller: MissionController = one.get_node(^"MissionController")
	var hash_one: String = MissionSmokeHarness.state_hash(one, one_controller)
	remove_child(one)
	var two: FlightSandbox = _mission()
	var two_controller: MissionController = two.get_node(^"MissionController")
	assert_str(MissionSmokeHarness.state_hash(two, two_controller)).is_equal(hash_one)


func test_hash_detects_partial_progress_ground_control_and_random_draws() -> void:
	var sandbox: FlightSandbox = _mission("res://content/missions/m03/mission.tres")
	var controller: MissionController = sandbox.get_node(^"MissionController")
	var first: String = MissionSmokeHarness.state_hash(sandbox, controller)
	var runtime: ObjectiveRuntime = controller.director.objectives()[0]
	runtime.held_s += 0.5
	assert_str(MissionSmokeHarness.state_hash(sandbox, controller)).is_not_equal(first)
	runtime.held_s -= 0.5
	controller.ground_battle._cp_control[0] += 0.25
	assert_str(MissionSmokeHarness.state_hash(sandbox, controller)).is_not_equal(first)
	controller.ground_battle._cp_control[0] -= 0.25
	assert_str(MissionSmokeHarness.state_hash(sandbox, controller)).is_equal(first)
	var stream: RandomNumberGenerator = Rng.stream(&"regression")
	var before: String = MissionSmokeHarness.state_hash(sandbox, controller)
	stream.randi()
	assert_str(MissionSmokeHarness.state_hash(sandbox, controller)).is_not_equal(before)


func test_parts_cover_every_mission_once() -> void:
	var all: PackedStringArray = MissionSmokeHarness.discover_missions(MissionSmokeHarness.MISSIONS_DIR)
	var joined: PackedStringArray = MissionSmokeHarness.part_of(all, "1/2")
	joined.append_array(MissionSmokeHarness.part_of(all, "2/2"))
	joined.sort()
	all.sort()
	assert_array(joined).is_equal(all)
