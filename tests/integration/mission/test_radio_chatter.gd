# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Radio chatter (M7-07): cooldowns, the busy-radio rule, urgent lines, no immediate repeats, wingman
## lines spoken by Command without wingmen, mission events reaching the HUD radio box, and the
## subtitles toggle (text hidden, line still on air).
extends GdUnitTestSuite

const CHATTER: String = "res://content/audio/radio_chatter.tres"
const SCENE: String = "res://src/mission/mission_sandbox.tscn"
const M03: String = "res://content/missions/m03/mission.tres"

var _lines: Array[ShowMessageActionDef] = []


func after_test() -> void:
	_lines.clear()
	SceneRouter.current_params = {}
	Settings.set_value(&"accessibility", &"subtitles", true)


func _radio() -> RadioChatter:
	var radio: RadioChatter = RadioChatter.new(load(CHATTER) as RadioChatterDef)
	radio.has_wingmen = true
	radio.line_requested.connect(func(m: ShowMessageActionDef) -> void: _lines.append(m))
	add_child(radio)
	auto_free(radio)
	radio.set_physics_process(false)
	return radio


func test_cue_cooldown_and_busy_radio_drop_non_urgent_lines() -> void:
	var radio: RadioChatter = _radio()
	assert_bool(radio.say(RadioCueDef.Event.PLAYER_KILL)).is_true()
	radio.now += 1.0
	# On air: a second kill line is dropped (cooldown and busy radio).
	assert_bool(radio.say(RadioCueDef.Event.PLAYER_KILL)).is_false()
	assert_bool(radio.say(RadioCueDef.Event.OBJECTIVE_COMPLETED)).is_false()
	# Urgent lines always get through.
	assert_bool(radio.say(RadioCueDef.Event.MISSILE_INCOMING)).is_true()
	radio.now += 20.0
	assert_bool(radio.say(RadioCueDef.Event.PLAYER_KILL)).is_true()
	assert_int(_lines.size()).is_equal(3)


func test_lines_never_repeat_back_to_back() -> void:
	var radio: RadioChatter = _radio()
	var previous: StringName = &""
	for i: int in 12:
		radio.now += 60.0
		assert_bool(radio.say(RadioCueDef.Event.PLAYER_KILL)).is_true()
		var line: ShowMessageActionDef = _lines.back()
		var key: StringName = line.text_key
		assert_str(String(key)).is_not_equal(String(previous))
		previous = key


func test_wingman_lines_come_from_command_without_wingmen() -> void:
	var radio: RadioChatter = _radio()
	radio.has_wingmen = false
	radio.say(RadioCueDef.Event.PLAYER_KILL)
	assert_int(_lines[0].speaker).is_equal(ShowMessageActionDef.Speaker.COMMAND)
	radio.has_wingmen = true
	radio.now += 60.0
	radio.say(RadioCueDef.Event.PLAYER_KILL)
	assert_int(_lines[1].speaker).is_equal(ShowMessageActionDef.Speaker.WINGMAN)


func test_scripted_messages_keep_the_radio_busy() -> void:
	var radio: RadioChatter = _radio()
	var scripted: ShowMessageActionDef = ShowMessageActionDef.new()
	scripted.text_key = &"MSG_M03_START"
	scripted.duration_s = 5.0
	radio._on_scripted_message(scripted)
	assert_bool(radio.say(RadioCueDef.Event.OBJECTIVE_COMPLETED)).is_false()
	radio.now += 8.0
	assert_bool(radio.say(RadioCueDef.Event.OBJECTIVE_COMPLETED)).is_true()


func test_mission_events_reach_the_hud_radio_box_and_subtitles_toggle() -> void:
	SceneRouter.current_params = {MissionController.PARAMS_KEY: M03}
	var sandbox: FlightSandbox = (load(SCENE) as PackedScene).instantiate()
	sandbox.use_device_input = false
	add_child(sandbox)
	auto_free(sandbox)
	var controller: MissionController = sandbox.get_node(^"MissionController")
	assert_object(controller.radio).is_not_null()
	var box: HudRadioBox = sandbox.find_child("HudRadioBox", true, false) as HudRadioBox
	box.sounds_enabled = false
	controller.radio.now += 120.0
	# A player kill (combat session signal) makes the wingman (or Command) speak.
	sandbox.combat_session.kill_recorded.emit(&"blue_fighter_t1", &"red_fighter_t1", true)
	assert_int(controller.radio.sent.size()).is_greater_equal(1)
	var key: StringName = controller.radio.sent[controller.radio.sent.size() - 1]
	assert_str(String(key)).starts_with("VO_WING_KILL_")
	await get_tree().process_frame
	box._queue.clear()
	box._left = 0.0
	box._next()
	Settings.set_value(&"accessibility", &"subtitles", false)
	controller.radio.now += 60.0
	sandbox.combat_session.kill_recorded.emit(&"blue_fighter_t1", &"red_fighter_t1", true)
	assert_object(box.on_air).is_not_null()
	assert_bool(box.subtitles_shown).is_false()
	assert_str(box.current_text()).is_empty()
	Settings.set_value(&"accessibility", &"subtitles", true)
	box._left = 0.0
	box._next()
	controller.radio.now += 60.0
	sandbox.combat_session.kill_recorded.emit(&"blue_fighter_t1", &"red_fighter_t1", true)
	assert_bool(box.subtitles_shown).is_true()
	assert_str(box.current_text()).contains(tr(box.on_air.text_key))
	assert_str(box.current_text()).starts_with(tr(&"RADIO_SPEAKER_WINGMAN"))


func test_ground_point_and_red_takeoff_lines() -> void:
	var radio: RadioChatter = _radio()
	radio._on_point_owner_changed(0, Team.Faction.RED)
	assert_str(String(radio.sent[0])).starts_with("VO_GND_LOST_")
	radio.now += 30.0
	radio._on_point_owner_changed(0, Team.Faction.BLUE)
	assert_str(String(radio.sent[1])).starts_with("VO_GND_CAPTURED_")
