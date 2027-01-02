# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Duel rules and match flow (M9-05, docs/12-multiplayer.md §1): two DuelGame nodes, host and guest,
## linked by the loopback transport and stepped by hand.
extends GdUnitTestSuite

const DUEL: DuelDef = preload("res://content/multiplayer/duel.tres")
const DELTA: float = 1.0 / 60.0

var _host: DuelGame
var _guest: DuelGame
var _host_results: Array[Team.Faction] = []
var _guest_results: Array[Team.Faction] = []


func before_test() -> void:
	_host_results = []
	_guest_results = []


func after_test() -> void:
	SlimBuild.forces_new_flight = false
	Settings.set_value(&"controls", &"ground_assist", false)


func _start(def: DuelDef, guest_team: Team.Faction = Team.Faction.RED, map_index: int = 0) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4
	var pair: Array[LoopbackTransport] = LoopbackTransport.create_pair(rng)
	for transport: LoopbackTransport in pair:
		transport.set_conditions(2, 1, 0.02, 0.0)
	var hello: NetMessage.Hello = NetMessage.Hello.new()
	if Settings.get_value(&"controls", &"ground_assist"):
		hello.options = NetMessage.Hello.OPTION_GROUND_ASSIST
	var host_session: NetSession = NetSession.new(pair[0], true, hello)
	host_session.guest_team = guest_team
	host_session.map_index = map_index
	var guest_session: NetSession = NetSession.new(pair[1], false, hello)
	# The guest learns side and map in the handshake, before its arena is built.
	for i: int in 20:
		host_session.poll()
		guest_session.poll()
	_host = _game(host_session, def)
	_guest = _game(guest_session, def)
	_host.match_ended.connect(_host_results.append)
	_guest.match_ended.connect(_guest_results.append)
	_run(20)
	assert_bool(_host.is_playing() or _guest.is_playing()).is_false()
	_host.set_ready()
	_guest.set_ready()
	_run(20)


func _game(session: NetSession, def: DuelDef) -> DuelGame:
	var game: DuelGame = auto_free(DuelGame.new(session, def, DuelControls.new(NullInputSource.new())))
	game.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(game)
	return game


func _run(ticks: int) -> void:
	for i: int in ticks:
		for game: DuelGame in [_host, _guest]:
			game._physics_process(DELTA)
			if game.world.process_mode == Node.PROCESS_MODE_INHERIT:
				game.world.blue._physics_process(DELTA)
				game.world.red._physics_process(DELTA)
				game.world.projectiles.step(DELTA)
				game.world.missiles.step(DELTA)
			game._after_tick()


func _shoot_down(victim: Team.Faction, killer: Node) -> void:
	var source: Team.Faction = Team.Faction.RED if victim == Team.Faction.BLUE else Team.Faction.BLUE
	var info: DamageInfo = DamageInfo.new(1000.0, DamageInfo.Type.BULLET, source, killer)
	_host.world.aircraft_of(victim).health.apply_damage(info)


func _rules(score_limit: int, time_limit: float) -> DuelDef:
	var def: DuelDef = DUEL.duplicate()
	def.score_limit = score_limit
	def.time_limit = time_limit
	def.respawn_delay = 0.5
	return def


func test_shipped_definition_is_valid() -> void:
	assert_array(DUEL.validate()).is_empty()
	var bomber: DuelDef = DUEL.duplicate()
	bomber.blue_aircraft = load("res://content/aircraft/blue_bomber_t1.tres")
	assert_array(bomber.validate()).is_not_empty()


func test_score_limit_ends_the_match_with_the_same_result_on_both_sides() -> void:
	_start(_rules(2, 300.0))
	_shoot_down(Team.Faction.RED, _host.world.blue)
	_run(60)
	assert_vector(_guest.score()).is_equal(Vector2i(1, 0))
	assert_bool(_guest.world.red.is_destroyed()).is_false()
	assert_array(_host_results).is_empty()
	_shoot_down(Team.Faction.RED, _host.world.blue)
	_run(20)
	assert_array(_host_results).is_equal([Team.Faction.BLUE])
	assert_array(_guest_results).is_equal([Team.Faction.BLUE])
	assert_vector(_guest.score()).is_equal(_host.score())


## Input of a pilot who dives (M8-36).
class DivePilot:
	extends InputSource

	func poll(_tick: int) -> ControlIntent:
		var intent: ControlIntent = ControlIntent.new()
		intent.pitch = -1.0
		return intent


func test_a_crash_is_the_same_on_both_sides_and_a_point_for_the_opponent() -> void:
	_start(_rules(3, 300.0))
	for diver: DuelGame in [_guest, _host]:
		var other: DuelGame = _host if diver == _guest else _guest
		var before: Vector2i = _host.score()
		(diver.controls as DuelControls).replace(DivePilot.new())
		var ticks: int = 0
		while _host.score() == before and ticks < 900:
			_run(1)
			ticks += 1
		(diver.controls as DuelControls).replace(NullInputSource.new())
		var point: Vector2i = Vector2i(1, 0) if diver.local_team() == Team.Faction.RED else Vector2i(0, 1)
		assert_vector(_host.score() - before).is_equal(point)
		_run(10)
		assert_vector(_guest.score()).is_equal(_host.score())
		assert_bool(other.world.aircraft_of(diver.local_team()).is_destroyed()).is_true()
		assert_bool(diver.local_aircraft().is_destroyed()).is_true()
		var crash_at: Vector3 = _host.world.aircraft_of(diver.local_team()).flight.position
		assert_vector(_guest.world.aircraft_of(diver.local_team()).flight.position).is_equal_approx(
			crash_at, Vector3.ONE * 12.0
		)
		_run(60)
		assert_bool(diver.local_aircraft().is_destroyed()).is_false()


func test_the_automatic_pull_up_of_the_guest_reaches_the_host() -> void:
	_start(_rules(3, 300.0))
	assert_object(_host.world.guest_aircraft().crash).is_not_null()
	_host.session.peer_options = NetMessage.Hello.OPTION_GROUND_ASSIST
	_host._start_match()
	assert_object(_host.world.guest_aircraft().crash).is_null()
	assert_object(_host.world.host_aircraft().crash).is_not_null()


func test_time_limit_ends_with_the_leader_or_a_draw() -> void:
	_start(_rules(5, 2.0))
	_run(160)
	assert_array(_host_results).is_equal([Team.Faction.NEUTRAL])
	assert_array(_guest_results).is_equal([Team.Faction.NEUTRAL])
	assert_float(_host.seconds_left()).is_equal(0.0)
	_host.set_ready()
	_guest.set_ready()
	_run(40)
	_shoot_down(Team.Faction.BLUE, _host.world.red)
	_run(160)
	assert_array(_host_results).is_equal([Team.Faction.NEUTRAL, Team.Faction.RED])
	assert_array(_guest_results).is_equal([Team.Faction.NEUTRAL, Team.Faction.RED])


func test_rematch_keeps_sides_and_starts_clean() -> void:
	_start(_rules(1, 300.0))
	assert_int(_host.local_team()).is_equal(Team.Faction.BLUE)
	assert_int(_guest.local_team()).is_equal(Team.Faction.RED)
	_shoot_down(Team.Faction.RED, _host.world.blue)
	_run(20)
	_host.set_ready()
	_run(30)
	assert_int(_host.matches_played).is_equal(1)
	_guest.set_ready()
	_run(30)
	assert_int(_host.matches_played).is_equal(2)
	assert_int(_guest.matches_played).is_equal(2)
	assert_int(_host.local_team()).is_equal(Team.Faction.BLUE)
	assert_int(_guest.local_team()).is_equal(Team.Faction.RED)
	assert_vector(_guest.score()).is_equal(Vector2i.ZERO)
	assert_int(_guest.guest.last_host_tick).is_greater(0)
	assert_float(_guest.guest.own.largest_correction).is_less(AircraftPredictor.OWN_SNAP_DISTANCE)


func test_host_chooses_side_and_map_for_both() -> void:
	_start(_rules(1, 300.0), Team.Faction.BLUE, 1)
	assert_int(_host.local_team()).is_equal(Team.Faction.RED)
	assert_int(_guest.local_team()).is_equal(Team.Faction.BLUE)
	for game: DuelGame in [_host, _guest]:
		assert_str(game.map.scene_file_path).is_equal(DUEL.maps[1].map_path)
		assert_object(game.world.projectiles.relief).is_not_null()
		assert_object(game.world.missiles.relief).is_not_null()
		assert_object(game.world.blue.flight.terrain).is_not_null()


## The guest predicts over the same hills as the host: corrections stay within the way of a tick or two that a
## late packet costs, as on flat ground.
func test_guest_prediction_follows_the_hills() -> void:
	Settings.set_value(&"controls", &"ground_assist", true)
	_start(_rules(5, 300.0), Team.Faction.RED, 1)
	var lowest: float = INF
	var highest: float = -INF
	for i: int in 30:
		_run(20)
		lowest = minf(lowest, _guest.world.red.flight.position.y)
		highest = maxf(highest, _guest.world.red.flight.position.y)
	assert_float(highest - lowest).is_greater(5.0)
	assert_float(_guest.guest.own.largest_correction).is_less(3.0)


func test_leaving_ends_the_session_for_the_peer() -> void:
	_start(_rules(5, 300.0))
	var reasons: Array[StringName] = []
	_guest.session_ended.connect(reasons.append)
	remove_child(_host)
	for i: int in 10:
		_guest._physics_process(DELTA)
	assert_array(reasons).is_equal([NetSession.REASON_QUIT])


func test_a_duel_leaves_campaign_saves_untouched() -> void:
	var before: String = _saves_digest()
	_start(_rules(1, 300.0))
	_shoot_down(Team.Faction.RED, _host.world.blue)
	_run(30)
	assert_str(_saves_digest()).is_equal(before)
	# Nothing in src/net/ can reach saves, credits or upgrades.
	for file: String in DirAccess.get_files_at("res://src/net"):
		if file.ends_with(".gd"):
			var source: String = FileAccess.get_file_as_string("res://src/net".path_join(file))
			for forbidden: String in ["SaveService", "Campaign", "SlotStore", "AircraftUnlocks"]:
				assert_bool(source.contains(forbidden)).is_false()


func _saves_digest() -> String:
	var parts: PackedStringArray = PackedStringArray()
	for dir: String in ["user://", SaveService.directory]:
		for file: String in DirAccess.get_files_at(dir):
			parts.append(file + FileAccess.get_md5(dir.path_join(file)))
	return "|".join(parts).md5_text()


## In the slim version a duel has the same land, sky and flying area as every other mode (M8-100), on both devices
## alike.
func test_the_slim_version_flies_duels_over_the_generated_land() -> void:
	SlimBuild.forces_new_flight = true
	_start(_rules(1, 300.0))
	for game: DuelGame in [_host, _guest]:
		assert_str(game.map.scene_file_path).is_equal(DUEL.maps[0].wide_map_path)
		assert_object(game.wide_land.clouds).is_not_null()
		assert_object(game.world.obstacles).is_instanceof(WideObstacles)
		assert_object(game.world.missiles.relief).is_instanceof(WideRelief)
		for aircraft: Aircraft in [game.world.blue, game.world.red]:
			assert_vector(aircraft.flight.bounds.size).is_equal(WideLand.bounds().size)
			assert_float(aircraft.flight.highest_point).is_equal(HighAir.of(aircraft.definition).top)
	for i: int in 50:
		var at: Vector2 = Vector2.from_angle(i * 1.3) * (3100.0 + i * 300.0)
		var height: float = _host.wide_land.ground.height_at(at.x, at.y)
		assert_float(_guest.wide_land.ground.height_at(at.x, at.y)).is_equal(height)


func test_the_full_version_keeps_the_small_arena() -> void:
	_start(_rules(1, 300.0))
	assert_object(_host.wide_land).is_null()
	assert_str(_host.map.scene_file_path).is_equal(DUEL.maps[0].map_path)
	assert_vector(_host.world.blue.flight.bounds.size).is_equal(DUEL.bounds.size)
