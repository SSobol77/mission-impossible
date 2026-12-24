# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## The template mission played by a script against FakeMissionWorld: objectives, triggers and the
## result must come out exactly as designed (M3-03 integration acceptance).
extends GdUnitTestSuite

const TEMPLATE: String = "res://content/missions/_template/mission.tres"
const DT: float = 1.0 / 60.0

var _director: MissionDirector
var _world: FakeMissionWorld
var _messages: Array[StringName] = []
var _weather: Array[int] = []
var _changes: Array[String] = []


func before_test() -> void:
	_director = auto_free(MissionDirector.new())
	add_child(_director)
	_director.set_physics_process(false)
	_world = FakeMissionWorld.new()
	_world.marker_total[&"aa_site_north"] = 2
	_world.markers[&"area_waypoint"] = Vector2(-800, 400)
	_world.position = Vector2(0, 1200)
	_messages.clear()
	_weather.clear()
	_changes.clear()
	_director.message_requested.connect(func(m: ShowMessageActionDef) -> void: _messages.append(m.text_key))
	_director.weather_requested.connect(func(w: SetWeatherActionDef) -> void: _weather.append(w.weather))
	_director.objective_state_changed.connect(
		func(id: StringName, _old: ObjectiveDef.State, new: ObjectiveDef.State) -> void:
			_changes.append("%s:%s" % [id, ObjectiveDef.state_name(new)])
	)


## Runs the director until mission time reaches `until_s` (or the mission ends).
func _run_until(until_s: float) -> void:
	while _director.time_s + DT * 0.5 < until_s and _director.phase == MissionDirector.Phase.RUNNING:
		_director.tick(DT)


func test_template_mission_three_star_run() -> void:
	var mission: MissionDef = load(TEMPLATE)
	_director.start(mission, _world)
	assert_array(_world.spawn_log).contains_exactly([&"red_wave_1", &"red_aa"])
	_run_until(20.0)
	_world.kill_group(&"red_wave_1", 2)
	_run_until(21.0)
	# Wave one down: the hidden secondary becomes active.
	assert_int(_director.objective_state(&"reach_waypoint")).is_equal(ObjectiveDef.State.ACTIVE)
	_world.position = Vector2(-780, 420)
	_run_until(31.0)
	assert_int(_director.objective_state(&"reach_waypoint")).is_equal(ObjectiveDef.State.COMPLETED)
	assert_array(_weather).contains_exactly([SetWeatherActionDef.Weather.OVERCAST])
	_run_until(61.0)
	assert_array(_world.spawn_log).contains_exactly([&"red_wave_1", &"red_aa", &"red_wave_2"])
	assert_array(_messages).contains_exactly([&"MSG_TEMPLATE_SECOND_WAVE"])
	_run_until(181.0)
	assert_int(_director.objective_state(&"no_losses")).is_equal(ObjectiveDef.State.COMPLETED)
	assert_int(_director.phase).is_equal(MissionDirector.Phase.RUNNING)
	_world.marker_alive[&"aa_site_north"] = 0
	_world.kill_count += 2
	_run_until(186.0)
	var result: MissionResult = _director.result
	assert_object(result).is_not_null()
	assert_bool(result.succeeded()).is_true()
	assert_int(result.reason).is_equal(MissionResult.Reason.PRIMARY_COMPLETED)
	assert_int(result.stars).is_equal(3)
	assert_int(result.kills).is_equal(4)
	assert_float(result.time_s).is_equal_approx(181.0 + DT, 0.02)
	# 150 base + 3 × 60 + 4 kills × 5.
	assert_int(result.credits).is_equal(350)
	assert_array(_messages).contains_exactly([&"MSG_TEMPLATE_SECOND_WAVE", &"MSG_TEMPLATE_WELL_DONE"])
	(
		assert_array(_changes)
		. contains_exactly(
			[
				"destroy_wave:active",
				"no_losses:active",
				"reach_waypoint:active",
				"reach_waypoint:completed",
				"no_losses:completed",
				"destroy_wave:completed",
			]
		)
	)
	assert_str(JSON.stringify(result.to_dict())).contains('"stars":3')


func test_template_mission_lost_aircraft_and_missed_waypoint() -> void:
	var mission: MissionDef = load(TEMPLATE)
	_director.start(mission, _world)
	_run_until(10.0)
	_world.losses = 1
	_world.kill_group(&"red_wave_1", 2)
	_run_until(20.0)
	# Bonus lost with the aircraft; the waypoint's 90 s limit runs out.
	assert_int(_director.objective_state(&"no_losses")).is_equal(ObjectiveDef.State.FAILED)
	_run_until(110.0)
	assert_int(_director.objective_state(&"reach_waypoint")).is_equal(ObjectiveDef.State.FAILED)
	_world.marker_alive[&"aa_site_north"] = 0
	_run_until(111.0)
	assert_bool(_director.result.succeeded()).is_true()
	assert_int(_director.result.stars).is_equal(1)
	assert_int(_director.result.credits).is_equal(150 + 60 + 2 * 5)


func test_template_mission_out_of_lives_fails() -> void:
	var mission: MissionDef = load(TEMPLATE)
	_director.start(mission, _world)
	_run_until(30.0)
	_world.kill_count = 1
	_world.out_of_lives = true
	_run_until(31.0)
	var result: MissionResult = _director.result
	assert_bool(result.succeeded()).is_false()
	assert_int(result.reason).is_equal(MissionResult.Reason.OUT_OF_LIVES)
	assert_int(result.stars).is_equal(0)
	assert_int(result.credits).is_equal(5)
	assert_int(result.objective_states[&"destroy_wave"]).is_equal(ObjectiveDef.State.FAILED)
	assert_int(result.objective_states[&"reach_waypoint"]).is_equal(ObjectiveDef.State.FAILED)


func test_director_runs_in_physics_process_and_respects_pause() -> void:
	var mission: MissionDef = load(TEMPLATE)
	_director.start(mission, _world)
	_director._physics_process(DT)
	assert_int(_director.ticks).is_equal(1)
	GameClock.set_paused(true)
	_director._physics_process(DT)
	GameClock.set_paused(false)
	assert_int(_director.ticks).is_equal(1)
