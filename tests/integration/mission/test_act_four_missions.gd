# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Act IV missions M16-M20 (M7-05): every mission validates on its Red Citadel map, the M17 convoy
## drives the pass toward the citadel gate, and the M20 finale runs through all of its stages
## (recon -> strike the HQ -> hold the airfield against the counter-attack) with an aircraft swap at
## the airfield in between; losing the airfield during the counter-attack fails it. The full role
## runs live in tools/probe_mission_roles.tscn (PROBE_MISSION=res://content/missions/m20/mission.tres).
extends GdUnitTestSuite

const SCENE: String = "res://src/mission/mission_sandbox.tscn"
const MISSIONS: Array[String] = [
	"res://content/missions/m16/mission.tres",
	"res://content/missions/m17/mission.tres",
	"res://content/missions/m18/mission.tres",
	"res://content/missions/m19/mission.tres",
	"res://content/missions/m20/mission.tres",
]
const M17: String = "res://content/missions/m17/mission.tres"
const M20: String = "res://content/missions/m20/mission.tres"
const SCOUT: String = "res://content/aircraft/blue_scout_t3.tres"
const BOMBER: String = "res://content/aircraft/blue_bomber_t3.tres"
const HQ: Array[StringName] = [&"hq_command", &"hq_comms", &"hq_power"]
const COUNTER: Array[StringName] = [&"counter_north", &"counter_escort", &"counter_east"]
const DT: float = 1.0 / 60.0

var _sandbox: FlightSandbox
var _controller: MissionController
var _finished: Array[MissionResult] = []


func after_test() -> void:
	SceneRouter.current_params = {}
	GameClock.set_paused(false)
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
	if _controller.aircraft_swap != null:
		_controller.aircraft_swap.set_physics_process(false)
	_controller.mission_finished.connect(func(r: MissionResult) -> void: _finished.append(r))


func _tick(seconds: float) -> void:
	for i: int in maxi(roundi(seconds / DT), 1):
		_controller.spawner.advance(DT)
		_controller.director.tick(DT)
		if _controller.aircraft_swap != null:
			_controller.aircraft_swap.tick(DT)


func _units(group_id: StringName) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for node: Node3D in _controller.spawner.active_units():
		if _controller.spawner.group_of(node) == group_id:
			out.append(node)
	return out


## Kills every living unit of the group; `source` must be the other team.
func _destroy(group_id: StringName, source: Team.Faction = Team.Faction.BLUE) -> void:
	for node: Node3D in _units(group_id):
		var health: Health = (node as GroundSite).health if node is GroundSite else (node as Aircraft).health
		if not health.is_dead():
			health.apply_damage(DamageInfo.new(100000.0, DamageInfo.Type.EXPLOSIVE, source, null))
	_tick(0.1)


func _state(objective_id: StringName) -> ObjectiveDef.State:
	return _controller.director.objective_runtime(objective_id).state


func _marker(marker_id: StringName) -> Vector2:
	return _controller.world.marker_position(marker_id)


func test_act_four_missions_validate_and_belong_to_act_four() -> void:
	var campaign: CampaignDef = load("res://content/campaign/blue_campaign.tres")
	for path: String in MISSIONS:
		var mission: MissionDef = load(path)
		assert_array(Array(mission.validate())).override_failure_message(path).is_empty()
		assert_object(mission.map_scene).override_failure_message(path).is_not_null()
		var node: CampaignMissionDef = campaign.mission(mission.id)
		assert_object(node).override_failure_message(path).is_not_null()
		assert_int(node.act).is_equal(4)
	# Only the finale has a hangar stop.
	var finale: MissionDef = load(M20)
	assert_str(String(finale.swap_area_marker)).is_equal("area_airfield")
	assert_int(finale.allowed_aircraft.size()).is_equal(3)


func test_m17_convoy_drives_the_pass_toward_the_gate() -> void:
	_load(M17, BOMBER)
	_tick(4.0)
	var trucks: Array[Node3D] = _units(&"trucks_a")
	assert_int(trucks.size()).is_greater_equal(1)
	var truck: ConvoyVehicle = trucks[0] as ConvoyVehicle
	assert_object(truck.lane()).is_not_null()
	var gate: Vector2 = _marker(&"area_gate")
	var start: Vector2 = Vector2(truck.global_position.x, truck.global_position.z)
	for i: int in 240:
		truck._physics_process(DT)
	var now: Vector2 = Vector2(truck.global_position.x, truck.global_position.z)
	assert_float(now.distance_to(gate)).is_less(start.distance_to(gate))
	# Trucks drive on the road bed, not under the terrain.
	assert_float(truck.global_position.y).is_between(0.0, 80.0)
	assert_int(_units(&"gate_east").size()).is_equal(1)


func test_m20_finale_runs_through_every_stage_with_a_hangar_swap() -> void:
	_load(M20, SCOUT)
	_tick(0.5)
	var player: Aircraft = _sandbox.aircraft
	assert_int(_state(&"recon")).is_equal(ObjectiveDef.State.ACTIVE)
	assert_int(_state(&"strike")).is_equal(ObjectiveDef.State.INACTIVE)
	assert_int(_state(&"hold")).is_equal(ObjectiveDef.State.INACTIVE)
	# Stage 1: fly over the three HQ buildings.
	for target: StringName in [&"target_hq_command", &"target_hq_comms", &"target_hq_power"]:
		player.place(_marker(target), 0.0, AltitudeBand.Band.HIGH)
		_tick(1.7)
	assert_int(_state(&"recon")).is_equal(ObjectiveDef.State.COMPLETED)
	assert_int(_state(&"strike")).is_equal(ObjectiveDef.State.ACTIVE)
	# Hangar stop: land on the airfield and take the bomber.
	player.place(_marker(&"area_airfield"), 0.0, AltitudeBand.Band.LOW)
	_tick(_controller.mission.swap_land_s + 0.2)
	assert_bool(_controller.aircraft_swap.available).is_true()
	assert_bool(_controller.aircraft_swap.swap(load(BOMBER) as AircraftDef)).is_true()
	assert_str(String(player.definition.id)).is_equal("blue_bomber_t3")
	assert_object(player.bomb_bay).is_not_null()
	# Stage 2: the HQ falls; the counter-attack starts and the hold begins.
	for group_id: StringName in HQ:
		_destroy(group_id)
	assert_int(_state(&"strike")).is_equal(ObjectiveDef.State.COMPLETED)
	assert_int(_state(&"hold")).is_equal(ObjectiveDef.State.ACTIVE)
	_tick(12.0)
	assert_int(_units(&"counter_north").size()).is_greater_equal(1)
	assert_int(_units(&"counter_escort").size()).is_equal(2)
	assert_array(_finished).is_empty()
	# Primary: the airfield stands until the counter-attack is over.
	_tick(140.0)
	assert_int(_finished.size()).is_equal(1)
	assert_int(_finished[0].outcome).is_equal(MissionResult.Outcome.SUCCESS)
	assert_int(_finished[0].reason).is_equal(MissionResult.Reason.PRIMARY_COMPLETED)


func test_m20_losing_the_airfield_in_the_counter_attack_fails() -> void:
	_load(M20, BOMBER)
	_tick(0.5)
	var player: Aircraft = _sandbox.aircraft
	for target: StringName in [&"target_hq_command", &"target_hq_comms", &"target_hq_power"]:
		player.place(_marker(target), 0.0, AltitudeBand.Band.HIGH)
		_tick(1.7)
	for group_id: StringName in HQ:
		_destroy(group_id)
	assert_int(_state(&"hold")).is_equal(ObjectiveDef.State.ACTIVE)
	_destroy(&"airfield", Team.Faction.RED)
	assert_int(_finished.size()).is_equal(1)
	assert_int(_finished[0].outcome).is_equal(MissionResult.Outcome.FAILURE)


func test_strike_pilot_holds_wings_level_while_its_glide_bombs_fall() -> void:
	_load(M17, BOMBER)
	_tick(0.1)
	var player: Aircraft = _sandbox.aircraft
	assert_bool(player.bomb_bay.weapon.guided).is_true()
	player.place(Vector2(0, 0), 0.0, AltitudeBand.Band.HIGH)
	var health: Health = auto_free(Health.new())
	health.configure(100.0, 0.0, Team.Faction.RED)
	var target: CombatTarget = CombatTarget.new(health, 6.0, AltitudeBand.Band.LOW, Vector2(0, -60))
	target.is_ground = true
	var targets: Array[CombatTarget] = [target]
	var pilot: StrikeInputSource = StrikeInputSource.new(
		player, StrikeInputSource.Attack.BOMBS, func() -> Array[CombatTarget]: return targets
	)
	pilot.egress_point = Vector2(2000, 0)
	# Inside the break-off distance: the pilot extends toward the egress point (a hard turn).
	pilot.poll(0)
	assert_float(absf(pilot.poll(1).steer.x)).is_greater(0.5)
	# A glide bomb of this aircraft in flight: wings level, so the bomb is not steered off.
	var muzzle: MuzzleState = MuzzleState.new()
	muzzle.shooter = player
	muzzle.team = Team.Faction.BLUE
	assert_int(player.bomb_pool.drop(player.bomb_bay.weapon, muzzle, 300.0)).is_greater_equal(0)
	assert_bool(pilot.guided_bombs_falling()).is_true()
	assert_float(pilot.poll(2).steer.x).is_equal(0.0)


func test_mission_starts_its_music_track_and_finishes_with_a_stinger() -> void:
	_load(M20, BOMBER)
	assert_str(String(Music.current_track_id())).is_equal("finale")
	assert_int(Music.level).is_equal(MusicLibraryDef.Level.EXPLORE)
	var inputs: MusicIntensity.Inputs = _controller.music_inputs()
	assert_bool(inputs.player_alive).is_true()
	assert_float(inputs.time_left_s).is_greater(0.0)
	_controller.director.abort()
	assert_bool(Music.is_stinger_playing()).is_true()
	Music.stop(0.0)
