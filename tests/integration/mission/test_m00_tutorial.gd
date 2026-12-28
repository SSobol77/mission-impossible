# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Mission M00 "First Flight" (M3-08) in the real mission scene: every step completed in order by
## the player's intent / band / kills, targets spawned by the steps, HUD prompts per input device.
## The mission is stepped manually (spawner + director); the player's intent is set directly as the
## aircraft would record it from its InputSource.
extends GdUnitTestSuite

const SCENE: String = "res://src/mission/mission_sandbox.tscn"
const M00: String = "res://content/missions/m00/mission.tres"
const DT: float = 1.0 / 60.0

var _sandbox: FlightSandbox
var _controller: MissionController
var _hud: MissionHud
var _device_before: InputDevice.Kind


func before_test() -> void:
	TranslationServer.set_locale("en")
	_device_before = InputDevice.active
	InputDevice.active = InputDevice.Kind.KEYBOARD_MOUSE
	SceneRouter.current_params = {MissionController.PARAMS_KEY: M00}
	_sandbox = (load(SCENE) as PackedScene).instantiate()
	_sandbox.use_device_input = false
	add_child(_sandbox)
	auto_free(_sandbox)
	_controller = _sandbox.get_node(^"MissionController")
	_hud = _sandbox.get_node(^"MissionHud")
	_controller.director.set_physics_process(false)
	_controller.spawner.set_physics_process(false)


func after_test() -> void:
	InputDevice.active = _device_before
	SceneRouter.current_params = {}
	GameClock.set_paused(false)


func _tick(seconds: float) -> void:
	for i: int in maxi(roundi(seconds / DT), 1):
		_controller.spawner.advance(DT)
		_controller.director.tick(DT)
	_hud._process(0.2)


func _training() -> ObjectiveRuntime:
	return _controller.director.objective_runtime(&"training")


func _intent(steer: Vector2, fire: bool = false) -> void:
	var intent: ControlIntent = ControlIntent.neutral()
	intent.steer = steer
	intent.fire_primary = fire
	_sandbox.aircraft.last_intent = intent


## Flies the figure with stick alone, without the assistant.
func _fly_figure(pitch: float, aileron: float) -> void:
	var player: Aircraft = _sandbox.aircraft
	var input: HeldInputSource = HeldInputSource.new()
	input.intent.assist = false
	input.intent.pitch = pitch
	input.intent.steer.x = aileron
	player.place(Vector2.ZERO, 0.0, AltitudeBand.Band.HIGH)
	player.input_source = input
	for i: int in 480:
		player._physics_process(DT)
	player.input_source = null
	_controller.director.tick(DT)


func _set_band(band: AltitudeBand.Band) -> void:
	var flight: FlightModel = _sandbox.aircraft.flight
	flight.band = band
	flight.target_band = band
	flight.band_transition = 0.0


## Waits out the pause between steps until `step_id` is prompted.
func _await_step(step_id: StringName) -> void:
	for i: int in 300:
		var step: TutorialStepDef = _training().current_step()
		if step != null and step.id == step_id:
			return
		_tick(DT)
	fail("step %s never started" % step_id)


## Stage the encounter but let the real flight and collision updates supply the outcome.
func _play_encounter(group_id: StringName, band: AltitudeBand.Band) -> void:
	var player: Aircraft = _sandbox.aircraft
	for node: Node3D in _controller.spawner.active_units():
		if _controller.spawner.group_of(node) != group_id:
			continue
		var health: Health = node.get(&"health")
		if health.is_dead():
			continue
		var pos: Vector3 = node.global_position
		var is_ground: bool = node is GroundSite
		player.place(Vector2(pos.x, pos.z + (400.0 if is_ground else 250.0)), 0.0, band)
		var input: HeldInputSource = HeldInputSource.new()
		input.intent.fire_primary = true
		player.input_source = input
		for i: int in 180:
			if is_ground:
				# Dive with the flight path on the target.
				var at: Vector3 = player.flight.position
				var sink: float = at.y / maxf(at.z - pos.z, 1.0) * player.flight.speed
				input.intent.pitch = clampf(-sink / player.definition.climb_rate, -1.0, 1.0)
			player._physics_process(DT)
			_sandbox.projectile_pool.step(DT)
			_tick(DT)
			if health.is_dead():
				return
		fail("The attack did not complete encounter %s" % group_id)
		return
	fail("No active encounter for %s" % group_id)


func test_m00_starts_with_the_first_prompt_and_no_targets() -> void:
	_tick(0.1)
	assert_str(String(_training().current_step().id)).is_equal("steer_left")
	assert_str(_hud.prompt_text).is_equal("Turn left: hold A")
	assert_int(_controller.spawner.group_spawned(&"target_drone")).is_equal(0)
	assert_int(_controller.spawner.group_spawned(&"red_aa_site")).is_equal(0)
	assert_bool(_hud.objective_lines.has(&"training")).is_true()
	assert_str(_hud.objective_lines[&"training"]).ends_with("0/11")


func test_prompts_follow_the_active_input_device() -> void:
	_tick(0.1)
	InputDevice.active = InputDevice.Kind.GAMEPAD
	_tick(0.1)
	assert_str(_hud.prompt_text).is_equal("Turn left: hold the left stick left")
	var touch: InputEventScreenTouch = InputEventScreenTouch.new()
	touch.pressed = true
	_hud._input(touch)
	assert_int(InputDevice.active).is_equal(InputDevice.Kind.TOUCH)
	assert_str(_hud.prompt_text).is_equal("Turn left: drag the left stick to the left")
	TranslationServer.set_locale("pl")
	_tick(0.1)
	assert_str(_hud.prompt_text).is_equal("Skręć w lewo: przeciągnij lewy drążek w lewo")
	TranslationServer.set_locale("en")


## The unit to destroy has a mark: on screen or as an arrow at the edge, from wherever the player is (M8-38).
func _assert_target_is_marked(group_id: StringName) -> void:
	var wanted: Array[Node3D] = _hud.contacts.objective_units
	assert_int(wanted.size()).is_equal(1)
	assert_str(String(_controller.spawner.group_of(wanted[0]))).is_equal(String(group_id))
	assert_str(_hud.pilot_hud.sight_label._target_text(_sandbox.aircraft)).is_not_empty()


func test_full_tutorial_completes_the_mission() -> void:
	_tick(0.1)
	_intent(Vector2(-1.0, 0.0))
	_tick(1.6)
	_await_step(&"steer_right")
	_intent(Vector2(1.0, 0.0))
	_tick(1.6)
	_await_step(&"throttle_up")
	_intent(Vector2(0.0, 1.0))
	_tick(1.6)
	_await_step(&"throttle_down")
	_intent(Vector2(0.0, -1.0))
	_tick(1.1)
	_await_step(&"climb")
	_intent(Vector2.ZERO)
	_set_band(AltitudeBand.Band.HIGH)
	_tick(1.1)
	_await_step(&"descend")
	_set_band(AltitudeBand.Band.MID)
	_tick(1.1)
	_await_step(&"loop")
	_tick(0.5)
	_await_step(&"loop")
	_controller._choose_lesson()
	assert_int(FlightAssist.lesson).is_equal(FlightAssist.Lesson.OFF)
	_fly_figure(1.0, 0.0)
	_await_step(&"roll")
	_fly_figure(0.0, 1.0)
	_await_step(&"fire")
	_controller._choose_lesson()
	assert_int(FlightAssist.lesson).is_equal(FlightAssist.Lesson.ON)
	_intent(Vector2.ZERO, true)
	_tick(1.1)
	_intent(Vector2.ZERO)
	_await_step(&"drone")
	_tick(0.1)
	assert_int(_controller.spawner.group_alive(&"target_drone")).is_equal(1)
	assert_str(_hud.prompt_text).contains("target drone")
	_assert_target_is_marked(&"target_drone")
	_play_encounter(&"target_drone", AltitudeBand.Band.MID)
	_tick(0.1)
	_await_step(&"aa_gun")
	_tick(0.1)
	assert_int(_controller.spawner.group_alive(&"red_aa_site")).is_equal(1)
	assert_str(_hud.prompt_text).contains("dive")
	_assert_target_is_marked(&"red_aa_site")
	_play_encounter(&"red_aa_site", AltitudeBand.Band.MID)
	_tick(0.2)
	assert_int(_controller.director.objective_state(&"training")).is_equal(ObjectiveDef.State.COMPLETED)
	assert_bool(_controller.is_running()).is_false()
	assert_str(_hud.prompt_text).is_empty()


## Moves and size changes of the radio box while M00 starts on a phone screen `dp` tall.
func _radio_changes_at_start(dp: float) -> int:
	UiScale.emulate(dp)
	_sandbox.free()
	_sandbox = (load(SCENE) as PackedScene).instantiate()
	_sandbox.use_device_input = false
	add_child(_sandbox)
	auto_free(_sandbox)
	_controller = _sandbox.get_node(^"MissionController")
	_hud = _sandbox.get_node(^"MissionHud")
	_controller.director.set_physics_process(false)
	_controller.spawner.set_physics_process(false)
	var changes: Array[int] = [0]
	_hud.radio_box().item_rect_changed.connect(func() -> void: changes[0] += 1)
	(_sandbox.get_node(^"SandboxMenu") as SandboxMenu).enable_touch(true)
	_hud.apply_safe_area()
	for i: int in 30:
		_tick(0.1)
		await get_tree().process_frame
	return changes[0]


func test_mission_starts_on_low_phone_screens() -> void:
	# On a phone 320 dp tall the radio box moved itself without end until the stack overflowed.
	TranslationServer.set_locale("pl")
	var window: Window = get_tree().root
	var old_size: Vector2i = window.size
	window.size = Vector2i(2340, 1080)
	for dp: float in [320.0, 340.0, 360.0]:
		var changes: int = await _radio_changes_at_start(dp)
		assert_int(changes).override_failure_message("%d dp: %d changes" % [dp, changes]).is_less(40)
	UiScale.emulate(0.0)
	window.size = old_size
	TranslationServer.set_locale("en")
