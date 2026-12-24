# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Hangar overlay (M7-05): the Hangar button shows only while the swap is available, the list
## pauses the mission and offers the other allowed aircraft, choosing one swaps and resumes, and
## leaving the airfield closes it.
extends GdUnitTestSuite

const AIRCRAFT: String = "res://src/flight/aircraft.tscn"
const FIGHTER: String = "res://content/aircraft/blue_fighter_t1.tres"
const BOMBER: String = "res://content/aircraft/blue_bomber_t1.tres"
const SCOUT: String = "res://content/aircraft/blue_scout_t1.tres"
const MAP: String = "res://content/missions/test_flight/map.tscn"
const DT: float = 1.0 / 60.0

var _world: FakeMissionWorld
var _player: Aircraft
var _swap: AircraftSwap
var _overlay: HangarOverlay


func before_test() -> void:
	TranslationServer.set_locale("en")
	InputActions.install()
	GameClock.set_paused(false)
	_world = FakeMissionWorld.new()
	_world.markers[&"area_airfield"] = Vector2(100.0, 100.0)
	_world.area_radius = 200.0
	_player = (load(AIRCRAFT) as PackedScene).instantiate()
	_player.definition = load(FIGHTER)
	add_child(_player)
	auto_free(_player)
	_player.set_physics_process(false)
	_player.place(Vector2(100.0, 100.0), 1.0)
	_swap = auto_free(AircraftSwap.new())
	add_child(_swap)
	_swap.set_physics_process(false)
	var m: MissionDef = MissionDef.new()
	m.id = &"swap"
	m.title_key = &"T"
	m.briefing_key = &"B"
	m.map_scene = load(MAP)
	m.mission_seed = 5
	m.allowed_aircraft = [load(FIGHTER), load(BOMBER), load(SCOUT)]
	m.swap_area_marker = &"area_airfield"
	m.swap_land_s = 1.0
	_swap.setup(m, _world, _player)
	_overlay = auto_free(HangarOverlay.new())
	add_child(_overlay)
	_overlay.attach(_swap)


func after_test() -> void:
	GameClock.set_paused(false)


func _land() -> void:
	_world.position = Vector2(100.0, 100.0)
	_world.band = AltitudeBand.Band.LOW
	for i: int in range(int(1.2 / DT)):
		_swap.tick(DT)


func test_button_shows_only_while_landed() -> void:
	assert_bool(_overlay.hangar_button.is_visible_in_tree()).is_false()
	_land()
	assert_bool(_overlay.hangar_button.is_visible_in_tree()).is_true()
	_world.position = Vector2(900.0, 900.0)
	_swap.tick(DT)
	assert_bool(_overlay.hangar_button.is_visible_in_tree()).is_false()


func test_open_pauses_and_lists_the_other_aircraft() -> void:
	_overlay.open()
	assert_bool(_overlay.is_open()).is_false()
	_land()
	_overlay.open()
	assert_bool(_overlay.is_open()).is_true()
	assert_bool(GameClock.is_paused()).is_true()
	assert_array(_overlay.choice_buttons.keys()).contains_exactly([&"blue_bomber_t1", &"blue_scout_t1"])
	assert_bool(_overlay.hangar_button.is_visible_in_tree()).is_false()
	assert_object(_overlay.get_viewport().gui_get_focus_owner()).is_same(_overlay.choice_buttons[&"blue_bomber_t1"])


func test_choosing_swaps_and_resumes() -> void:
	_land()
	_overlay.open()
	_overlay.choice_buttons[&"blue_bomber_t1"].pressed.emit()
	assert_bool(_overlay.is_open()).is_false()
	assert_bool(GameClock.is_paused()).is_false()
	assert_str(String(_player.definition.id)).is_equal("blue_bomber_t1")
	assert_int(_swap.swaps).is_equal(1)


func test_take_off_resumes_without_a_swap() -> void:
	_land()
	_overlay.open()
	_overlay.take_off_button.pressed.emit()
	assert_bool(_overlay.is_open()).is_false()
	assert_bool(GameClock.is_paused()).is_false()
	assert_str(String(_player.definition.id)).is_equal("blue_fighter_t1")
	assert_int(_swap.swaps).is_equal(0)


func test_hangar_action_opens_and_cancel_closes() -> void:
	_land()
	var open_event: InputEventAction = InputEventAction.new()
	open_event.action = InputActions.HANGAR
	open_event.pressed = true
	_overlay._unhandled_input(open_event)
	assert_bool(_overlay.is_open()).is_true()
	var cancel: InputEventAction = InputEventAction.new()
	cancel.action = &"ui_cancel"
	cancel.pressed = true
	_overlay._unhandled_input(cancel)
	assert_bool(_overlay.is_open()).is_false()
	assert_bool(GameClock.is_paused()).is_false()
