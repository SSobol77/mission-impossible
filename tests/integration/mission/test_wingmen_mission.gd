# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Wingmen in a mission (M4-06): `MissionDef.wingmen` places allied AI in formation next to the
## player; the HUD radial and the 1/2/3 keys issue commands and the radio acknowledges them.
extends GdUnitTestSuite

const SCENE: String = "res://src/mission/mission_sandbox.tscn"
const TEMPLATE: String = "res://content/missions/_template/mission.tres"
const WINGMAN: String = "res://content/ai/wingman.tres"

var _sandbox: FlightSandbox
var _controller: MissionController
var _hud: MissionHud


func after_test() -> void:
	SceneRouter.current_params = {}


func _load(count: int) -> void:
	var mission: MissionDef = (load(TEMPLATE) as MissionDef).duplicate()
	mission.wingmen = count
	mission.wingman_profile = load(WINGMAN)
	SceneRouter.current_params = {MissionController.PARAMS_KEY: mission}
	_sandbox = (load(SCENE) as PackedScene).instantiate()
	_sandbox.use_device_input = false
	add_child(_sandbox)
	auto_free(_sandbox)
	_controller = _sandbox.get_node(^"MissionController")
	_hud = _sandbox.get_node(^"MissionHud")


func test_mission_places_wingmen_in_formation_and_binds_the_radial() -> void:
	_load(2)
	var squad: WingmanSquad = _controller.wingmen
	assert_object(squad).is_not_null()
	assert_int(squad.alive_count()).is_equal(2)
	assert_float(squad.max_slot_error()).is_less(1.0)
	for w: Aircraft in squad.wingmen:
		assert_int(w.definition.team).is_equal(Team.Faction.BLUE)
		assert_bool(_sandbox.projectile_pool.targets().has(w.combat_target)).is_true()
		assert_object(w.input_source).is_instanceof(AiInputSource)
	assert_bool(_hud.wingman_radial.visible).is_true()
	_hud.wingman_radial.toggle()
	assert_bool(_hud.wingman_radial.option_buttons[2].visible).is_true()
	_hud.wingman_radial.option_buttons[2].pressed.emit()
	assert_bool(_hud.wingman_radial.is_open).is_false()
	for pilot: AiInputSource in squad.pilots:
		assert_int(pilot.command).is_equal(AiInputSource.Command.ENGAGE_GROUND)


func test_keys_issue_commands_and_radio_acknowledges() -> void:
	_load(1)
	InputActions.install()
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_2
	key.physical_keycode = KEY_2
	key.pressed = true
	_hud.wingman_radial._unhandled_input(key)
	assert_int(_controller.wingmen.pilots[0].command).is_equal(AiInputSource.Command.COVER)
	var radio: HudRadioBox = _hud.find_child("HudRadioBox", true, false) as HudRadioBox
	assert_str(radio.current_text()).contains(tr(&"HUD_WING_ACK_COVER"))


func test_radial_hidden_without_wingmen() -> void:
	_load(0)
	assert_object(_controller.wingmen).is_null()
	assert_bool(_hud.wingman_radial.visible).is_false()


func test_mission_with_wingmen_needs_a_profile() -> void:
	var mission: MissionDef = (load(TEMPLATE) as MissionDef).duplicate()
	mission.wingmen = 1
	assert_str(", ".join(mission.validate())).contains("wingman_profile")


func test_wingman_uses_current_mission_stream_and_hashes_decisions() -> void:
	Rng.seed_mission(123)
	_load(1)
	var pilot: AiInputSource = _controller.wingmen.pilots[0]
	assert_bool(pilot._rng == Rng.stream(&"wingmen")).is_true()
	var before: String = MissionSmokeHarness.state_hash(_sandbox, _controller)
	pilot._pending_timer += 0.125
	assert_str(MissionSmokeHarness.state_hash(_sandbox, _controller)).is_not_equal(before)
