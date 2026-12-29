# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Mission M01 "Eyes on the River" (M3-09): the mission equips its scout, the recon camera is the
## scout's held special, photos need the camera, and the scripted route pilot reaches the fords.
extends GdUnitTestSuite

const SCENE: String = "res://src/mission/mission_sandbox.tscn"
const M01: String = "res://content/missions/m01/mission.tres"
const M00: String = "res://content/missions/m00/mission.tres"
const FIGHTER: String = "res://content/aircraft/blue_fighter_t1.tres"
const SCOUT: String = "res://content/aircraft/blue_scout_t1.tres"
const DT: float = 1.0 / 60.0

var _sandbox: FlightSandbox
var _controller: MissionController


func after_test() -> void:
	SceneRouter.current_params = {}


func _load(mission_path: String, extra: Dictionary = {}) -> void:
	var params: Dictionary = {MissionController.PARAMS_KEY: mission_path}
	params.merge(extra)
	SceneRouter.current_params = params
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


func test_mission_equips_its_allowed_aircraft() -> void:
	_load(M01)
	assert_str(String(_sandbox.aircraft.definition.id)).is_equal("blue_scout_t1")
	assert_float(_sandbox.aircraft.health.hp).is_equal_approx(60.0, 0.01)
	assert_int(_sandbox.aircraft.flare_charges).is_equal(0)


func test_player_aircraft_is_the_players_choice() -> void:
	var m01: MissionDef = load(M01)
	var fighter: AircraftDef = load(FIGHTER)
	var scout: AircraftDef = load(SCOUT)
	assert_str(String(MissionController.player_aircraft(m01, null).id)).is_equal("blue_scout_t1")
	# The scout is recommended, the choice is the player's (M8-30).
	assert_str(String(MissionController.player_aircraft(m01, fighter).id)).is_equal("blue_fighter_t1")
	# Aircraft outside the player's roster are refused.
	var red: AircraftDef = load("res://content/aircraft/red_fighter_t1.tres")
	assert_str(String(MissionController.player_aircraft(m01, red).id)).is_equal("blue_scout_t1")
	assert_str(String(MissionController.player_aircraft(m01, SCOUT).id)).is_equal("blue_scout_t1")
	var m00: MissionDef = load(M00)
	assert_str(String(MissionController.player_aircraft(m00, null).id)).is_equal("blue_fighter_t1")
	assert_str(String(MissionController.player_aircraft(m00, scout).id)).is_equal("blue_scout_t1")
	assert_object(MissionController.player_aircraft(null, scout)).is_null()


func test_camera_is_the_scouts_held_special() -> void:
	_load(M01)
	var player: Aircraft = _sandbox.aircraft
	assert_bool(player.camera_active()).is_false()
	var intent: ControlIntent = ControlIntent.neutral()
	intent.special = true
	player.last_intent = intent
	assert_bool(player.camera_active()).is_true()
	assert_bool(_controller.world.player_camera_active()).is_true()


func test_photo_over_a_ford_needs_the_camera() -> void:
	_load(M01)
	var player: Aircraft = _sandbox.aircraft
	var ford: Node3D = _controller.spawner.marker(&"ford_1") as Node3D
	player.place(Vector2(ford.global_position.x, ford.global_position.z), 0.0, AltitudeBand.Band.HIGH)
	_tick(2.0)
	var photos: ObjectiveRuntime = _controller.director.objective_runtime(&"photos")
	assert_int(photos.progress).is_equal(0)
	var intent: ControlIntent = ControlIntent.neutral()
	intent.special = true
	player.last_intent = intent
	_tick(1.6)
	assert_int(photos.progress).is_equal(1)
	assert_int(photos.goal).is_equal(4)


## Aircraft without the recon camera photograph by themselves, slower than the scout (M8-30).
func test_camera_pod_photographs_without_the_special_input() -> void:
	_load(M01, {MissionController.AIRCRAFT_KEY: FIGHTER})
	var player: Aircraft = _sandbox.aircraft
	assert_str(String(player.definition.id)).is_equal("blue_fighter_t1")
	var ford: Node3D = _controller.spawner.marker(&"ford_1") as Node3D
	player.place(Vector2(ford.global_position.x, ford.global_position.z), 0.0, AltitudeBand.Band.HIGH)
	var photos: ObjectiveRuntime = _controller.director.objective_runtime(&"photos")
	var recon: ReconTargetsDef = photos.def
	_tick(recon.photo_time_s + 0.1)
	assert_int(photos.progress).is_equal(0)
	assert_float(HudCameraRing.progress_of(_controller.director.objectives())).is_greater(0.5)
	_tick(recon.photo_time_s / recon.pod_rate - recon.photo_time_s)
	assert_int(photos.progress).is_equal(1)
	assert_int(player.flare_charges).is_equal(player.definition.special_charges)


func test_wingmen_fly_the_recommended_type_beside_another_choice() -> void:
	var m09: String = "res://content/missions/m09/mission.tres"
	_load(m09, {MissionController.AIRCRAFT_KEY: "res://content/aircraft/blue_bomber_t1.tres"})
	assert_str(String(_sandbox.aircraft.definition.id)).is_equal("blue_bomber_t1")
	assert_str(String(_controller.wingmen.wingmen[0].definition.id)).is_equal("blue_fighter_t1")


func test_waypoint_pilot_steers_to_its_waypoints_in_order() -> void:
	_load(M01)
	var player: Aircraft = _sandbox.aircraft
	player.place(Vector2.ZERO, 0.0, AltitudeBand.Band.MID)
	var route: PackedVector2Array = PackedVector2Array([Vector2(500, 0), Vector2(0, 30)])
	var pilot: WaypointInputSource = WaypointInputSource.new(player, route, AltitudeBand.Band.HIGH)
	pilot.hold_special = true
	var first: ControlIntent = pilot.poll(0)
	assert_bool(first.special).is_true()
	assert_int(first.altitude_request).is_equal(1)
	assert_float(absf(first.steer.x)).is_greater(0.5)
	# Reaching a waypoint advances to the next one; the last one ends the route.
	player.place(Vector2(490, 0), 0.0, AltitudeBand.Band.HIGH)
	pilot.poll(1)
	assert_int(pilot.index).is_equal(1)
	player.place(Vector2(0, 0), 0.0, AltitudeBand.Band.HIGH)
	pilot.poll(2)
	assert_bool(pilot.is_done()).is_true()
	assert_int(pilot.poll(3).altitude_request).is_equal(0)


## Holds the special input every tick (Mark on the first press, then the camera).
class HoldSpecial:
	extends InputSource

	func poll(_tick: int) -> ControlIntent:
		var intent: ControlIntent = ControlIntent.neutral()
		intent.special = true
		return intent


func test_scout_marks_the_enemy_ahead_and_the_hud_shows_the_kit() -> void:
	_load(M01)
	var player: Aircraft = _sandbox.aircraft
	var hud: MissionHud = _sandbox.get_node(^"MissionHud")
	assert_object(player.mark_ability).is_not_null()
	# Radar range comes from the scout's definition (1,200 m).
	assert_float(hud.radar().range_m).is_equal(1200.0)
	var enemy: Node3D = null
	for unit: Node3D in _controller.spawner.active_units():
		if HudContacts.unit_team(unit) == Team.Faction.RED and HudContacts.unit_alive(unit):
			enemy = unit
			break
	assert_object(enemy).is_not_null()
	var target: CombatTarget = enemy.get(&"combat_target")
	# 300 m south of the enemy, heading north (-Z) straight at it.
	player.place(target.ground_pos + Vector2(0, 300), 0.0, AltitudeBand.Band.HIGH)
	player.input_source = HoldSpecial.new()
	player._physics_process(DT)
	assert_object(player.mark_ability.target).is_same(target)
	assert_bool(target.health.is_marked()).is_true()
	assert_bool(hud.contacts.is_marked(enemy)).is_true()
	hud._process(0.2)
	hud.pilot_hud.status.refresh()
	assert_bool(hud.camera_ring.visible).is_true()
	var icon: HudCooldownIcon = _sandbox.get_node(^"MissionHud").find_child("Mark", true, false)
	assert_bool(icon.visible).is_true()
	assert_float(icon.ratio).is_less(0.1)
	# Destroying the scout ends the mark.
	player.health.apply_damage(DamageInfo.new(1000.0, DamageInfo.Type.BULLET, Team.Faction.NEUTRAL))
	assert_bool(target.health.is_marked()).is_false()


## M8-64: places to photograph are blue cameras, disappear when done and keep their numbers; the HUD names the key.
func test_photo_points_disappear_and_the_hud_names_the_key() -> void:
	var before: InputDevice.Kind = InputDevice.active
	InputDevice.active = InputDevice.Kind.KEYBOARD_MOUSE
	_load(M01)
	var hud: MissionHud = _controller.get_parent().find_child("MissionHud", true, false)
	_tick(0.1)
	hud._process(0.2)
	assert_int(hud.contacts.objective_points.size()).is_equal(4)
	assert_bool(hud.contacts.has_photo_points()).is_true()
	assert_bool(HudContacts.color(HudContacts.Kind.PHOTO) == HudContacts.color(HudContacts.Kind.OBJECTIVE)).is_false()
	var ids: Array[StringName] = hud.contacts.objective_points.keys()
	var place: Vector2 = hud.contacts.objective_points[ids[0]]
	_sandbox.aircraft.place(place, 0.0, AltitudeBand.Band.HIGH)
	hud._process(0.2)
	assert_str(hud.prompt_text).contains(" C ")
	for runtime: ObjectiveRuntime in _controller.director.objectives():
		if runtime.def is ReconTargetsDef:
			runtime.photographed[ids[0]] = true
	_tick(0.1)
	hud._process(0.2)
	assert_bool(hud.contacts.objective_points.has(ids[0])).is_false()
	assert_int(hud.contacts.point_numbers[ids[1]]).is_equal(2)
	assert_str(hud.prompt_text).is_empty()
	var switches: PilotSwitches = hud.pilot_hud.switches
	switches.refresh()
	assert_bool(switches.photo_plate.visible).is_true()
	assert_array(PilotSwitches.carried(_sandbox.aircraft)).not_contains([DeviceInputSource.Weapon.SPECIAL])
	InputDevice.active = before
