# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## The target drone of M00 is easy prey (M8-38): a beginner shoots it down soon, wherever the player happens to be when
## it appears. The beginner flies towards the mark of the drone, follows the lead mark of the sight half a second late,
## fires when it is roughly ahead and flies straight on for a while after coming too close.
extends GdUnitTestSuite

const SCENE: String = "res://src/mission/mission_sandbox.tscn"
const M00: String = "res://content/missions/m00/mission.tres"
const DT: float = 1.0 / 60.0
const LONGEST_S: float = 90.0
const MEAN_S: float = 45.0
const REACTION_TICKS: int = 30
## The beginner is content with this heading error and fires within the second one.
const CALM_DEG: float = 3.0
const FIRE_DEG: float = 7.0
## Turn rate asked for per degree of error, 1/s: slow enough not to swing to and fro with the reaction time.
const GAIN: float = 1.5
const TOO_CLOSE_M: float = 80.0
const PASS_TICKS: int = 240
## Place of the player when the drone appears (metres on the map) and heading.
const STARTS: Array[Vector3] = [
	Vector3(0, 1200, 0), Vector3(300, 100, 180), Vector3(-700, 200, 90), Vector3(500, 900, 270)
]


func after_test() -> void:
	SceneRouter.current_params = {}
	GameClock.set_paused(false)


func _seconds_to_kill(aircraft_id: String, start: Vector3) -> float:
	SceneRouter.current_params = {
		MissionController.PARAMS_KEY: M00,
		MissionController.AIRCRAFT_KEY: "res://content/aircraft/%s.tres" % aircraft_id,
	}
	var sandbox: FlightSandbox = (load(SCENE) as PackedScene).instantiate()
	sandbox.use_device_input = false
	add_child(sandbox)
	var controller: MissionController = sandbox.get_node(^"MissionController")
	controller.director.set_physics_process(false)
	controller.spawner.set_physics_process(false)
	sandbox.set_physics_process(false)
	var player: Aircraft = sandbox.aircraft
	player.set_physics_process(false)
	for group: SpawnGroupDef in controller.director.mission.spawn_groups:
		if group.id == &"target_drone":
			controller.spawner.request(group)
	controller.spawner.advance(DT)
	var drone: Aircraft = controller.spawner.active_units()[0] as Aircraft
	drone.set_physics_process(false)
	player.place(Vector2(start.x, start.y), start.z, AltitudeBand.Band.MID)
	var beginner: HeldInputSource = HeldInputSource.new()
	player.input_source = beginner
	var errors: PackedFloat32Array = PackedFloat32Array()
	errors.resize(REACTION_TICKS)
	var seconds: float = 0.0
	var passing: int = 0
	while seconds < LONGEST_S and not drone.is_destroyed():
		var weapon: WeaponDef = player.primary_gun.weapon
		var to: Vector2 = drone.combat_target.ground_pos - player.combat_target.ground_pos
		var mark: Vector2 = AimSolver.lead_point(
			player.combat_target.ground_pos,
			player.combat_target.velocity,
			drone.combat_target.ground_pos,
			drone.combat_target.velocity,
			weapon.projectile_speed
		)
		var heading: float = FlightModel.heading_of(mark - player.combat_target.ground_pos)
		errors.append(wrapf(heading - player.flight.heading, -180.0, 180.0))
		var seen: float = errors[errors.size() - REACTION_TICKS]
		beginner.intent.steer.x = (
			0.0 if absf(seen) < CALM_DEG else clampf(seen * GAIN / player.definition.max_turn_rate, -1.0, 1.0)
		)
		beginner.intent.fire_primary = absf(seen) < FIRE_DEG and to.length() < weapon.range_m
		passing = PASS_TICKS if to.length() < TOO_CLOSE_M else passing - 1
		if passing > 0:
			beginner.intent.steer.x = 0.0
		player._physics_process(DT)
		drone._physics_process(DT)
		sandbox.projectile_pool.step(DT)
		seconds += DT
	sandbox.free()
	return seconds


func test_a_beginner_shoots_the_drone_down_soon() -> void:
	for aircraft_id: String in ["blue_fighter_t1", "blue_biplane_t1", "blue_bomber_t1"]:
		var total: float = 0.0
		for start: Vector3 in STARTS:
			var seconds: float = _seconds_to_kill(aircraft_id, start)
			assert_float(seconds).override_failure_message("%s from %s" % [aircraft_id, start]).is_less(LONGEST_S)
			total += seconds
		assert_float(total / STARTS.size()).is_less(MEAN_S)
