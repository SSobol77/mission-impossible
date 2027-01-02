# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## View behind the aircraft (M8-21): camera, choice of the view, the instruments with real values, and the layout of
## the glass panels in missions and training flights.
extends GdUnitTestSuite

const MISSION: String = "res://src/mission/mission_sandbox.tscn"
const DOGFIGHT: String = "res://src/mission/dogfight_sandbox.tscn"
const TEST_FLIGHT: String = "res://src/mission/test_flight.tscn"
const BOMBER: String = "res://content/aircraft/blue_bomber_t1.tres"
const FIGHTER: String = "res://content/aircraft/blue_fighter_t1.tres"

var _sandbox: FlightSandbox


func before_test() -> void:
	TranslationServer.set_locale("en")
	SceneRouter.current_params = {}
	Settings.set_value(&"controls", &"flight_view", FlightView.BEHIND)


func after_test() -> void:
	Settings.set_value(&"controls", &"flight_view", FlightView.BEHIND)
	SlimBuild.forces_new_flight = false


func _open(scene: String) -> void:
	_sandbox = (load(scene) as PackedScene).instantiate()
	_sandbox.use_device_input = false
	add_child(_sandbox)
	auto_free(_sandbox)


func _menu() -> SandboxMenu:
	return _sandbox.get_node(^"SandboxMenu")


func _mission_hud() -> MissionHud:
	return _sandbox.get_node(^"MissionHud")


func _on_screen(world: Vector3) -> float:
	var camera: Camera3D = _sandbox.camera_rig.camera
	return camera.unproject_position(world).y / camera.get_viewport().get_visible_rect().size.y


func test_view_is_behind_unless_the_player_chose_the_other_one() -> void:
	assert_int(FlightView.resolve(FlightView.ABOVE)).is_equal(CameraRig.View.ABOVE)
	assert_int(FlightView.resolve(FlightView.BEHIND)).is_equal(CameraRig.View.BEHIND)
	# Stored by the version before M8-22.
	assert_int(FlightView.resolve(&"auto")).is_equal(CameraRig.View.BEHIND)


func test_touch_missions_fly_behind_the_aircraft_and_the_view_button_switches() -> void:
	_open(MISSION)
	var menu: SandboxMenu = _menu()
	menu.enable_touch(false)
	assert_bool(menu.looks_ahead()).is_true()
	assert_bool(_mission_hud().pilot_hud.compact).is_true()
	var state: TouchState = menu.touch_controls.state
	_press(state, 0, state.layout.centers[TouchLayout.TouchButton.FIRE])
	_press(state, 1, state.layout.centers[TouchLayout.TouchButton.VIEW])
	assert_bool(menu.looks_ahead()).is_false()
	# The guns keep firing while the view changes.
	assert_bool(state.is_pressed(TouchLayout.TouchButton.FIRE)).is_true()
	_press(state, 2, state.layout.centers[TouchLayout.TouchButton.VIEW])
	assert_bool(menu.looks_ahead()).is_true()


func test_special_button_shows_what_it_does() -> void:
	_open(MISSION)
	var menu: SandboxMenu = _menu()
	menu.enable_touch(false)
	var controls: TouchControls = menu.touch_controls
	var aircraft: Aircraft = _sandbox.aircraft
	aircraft.definition = aircraft.definition.duplicate()
	aircraft.definition.special_ability_id = Aircraft.RECON_CAMERA_ABILITY
	controls._process(0.1)
	assert_str(controls.label_key(TouchLayout.TouchButton.SPECIAL)).is_equal("TOUCH_PHOTO")
	assert_bool(controls._special_ready).is_true()
	aircraft.definition.special_ability_id = Aircraft.FLARES_ABILITY
	aircraft.flare_charges = 0
	controls._process(0.1)
	assert_str(controls.label_key(TouchLayout.TouchButton.SPECIAL)).is_equal("TOUCH_FLARES")
	assert_bool(controls._special_ready).is_false()


func test_second_button_names_the_weapon_and_counts_it() -> void:
	_open(MISSION)
	var menu: SandboxMenu = _menu()
	menu.enable_touch(false)
	var controls: TouchControls = menu.touch_controls
	var aircraft: Aircraft = _sandbox.aircraft
	aircraft.swap_definition(load(BOMBER) as AircraftDef)
	controls._process(0.1)
	assert_str(controls.label_key(TouchLayout.TouchButton.SECONDARY)).is_equal("TOUCH_BOMBS")
	assert_str(controls.caption(TouchLayout.TouchButton.SECONDARY)).ends_with(" %d" % aircraft.bomb_bay.ammo_left)
	aircraft.swap_definition(load(FIGHTER) as AircraftDef)
	controls._process(0.1)
	assert_str(controls.label_key(TouchLayout.TouchButton.SECONDARY)).is_equal("TOUCH_MISSILES")


func _press(state: TouchState, finger: int, at: Vector2) -> void:
	var touch: InputEventScreenTouch = InputEventScreenTouch.new()
	touch.index = finger
	touch.position = at
	touch.pressed = true
	state.handle_event(touch)


func test_camera_behind_shows_the_horizon_above_the_aircraft() -> void:
	_open(TEST_FLIGHT)
	var rig: CameraRig = _sandbox.camera_rig
	var at: Vector3 = _sandbox.aircraft.get_global_transform_interpolated().origin
	rig.set_view(CameraRig.View.BEHIND, true)
	rig.snap()
	var ahead: Vector3 = Vector3(sin(deg_to_rad(rig.yaw)), 0.0, -cos(deg_to_rad(rig.yaw)))
	var level: Vector3 = Vector3(at.x, rig.camera.global_position.y, at.z) + ahead * 1.0e5
	assert_float(_on_screen(level)).is_between(0.12, 0.25)
	assert_float(_on_screen(at)).is_between(0.6, 0.75)
	rig.set_view(CameraRig.View.ABOVE, true)
	rig.snap()
	assert_float(_on_screen(level)).is_less(0.0)


func test_key_switches_the_view_and_keeps_the_choice() -> void:
	_open(MISSION)
	var menu: SandboxMenu = _menu()
	assert_bool(menu.looks_ahead()).is_true()
	var press: InputEventAction = InputEventAction.new()
	press.action = InputActions.VIEW
	press.pressed = true
	menu._unhandled_input(press)
	assert_bool(menu.looks_ahead()).is_false()
	var kept: StringName = Settings.get_value(&"controls", &"flight_view")
	assert_str(kept).is_equal("above")
	await _assert_computer_instruments()
	# From above the compass shows little of what lies around: the arrows at the edges stay.
	assert_bool(_mission_hud()._indicators.edge_arrows).is_true()
	menu._unhandled_input(press)
	assert_bool(menu.looks_ahead()).is_true()
	await _assert_computer_instruments()


## M8-40: a computer has the glass instruments in every view, never the controls of a touch screen.
func _assert_computer_instruments() -> void:
	var hud: MissionHud = _mission_hud()
	await await_idle_frame()
	await await_idle_frame()
	assert_object(_menu().touch_controls).is_null()
	assert_array(_sandbox.find_children("*", "TouchControls", true, false)).is_empty()
	var pilot: PilotHud = hud.pilot_hud
	var parts: Array[Control] = [pilot.gauge, pilot.map, pilot.status, pilot.compass]
	parts.append_array([pilot.horizon, pilot.altimeter, pilot.switches])
	for part: Control in parts:
		assert_bool(part.is_visible_in_tree()).override_failure_message(str(part)).is_true()
	assert_bool(hud.radar().visible).is_false()
	assert_bool(hud.objective_tracker().glass).is_true()
	assert_float(hud.pilot_hud.map.range_m).is_equal(_sandbox.aircraft.definition.radar_range)


func test_glass_panels_do_not_overlap() -> void:
	_open(MISSION)
	var hud: MissionHud = _mission_hud()
	hud.show_message(ShowMessageActionDef.new())
	await await_idle_frame()
	await await_idle_frame()
	hud._process(0.2)
	var pilot: PilotHud = hud.pilot_hud
	var parts: Dictionary[String, Rect2] = {
		"objectives": hud.objective_tracker().text_rect(),
		"clock": hud._timer.text_rect(),
		"compass": pilot.compass_rect(),
		"gauge": pilot.gauge.get_global_rect(),
		"map": pilot.map.get_global_rect(),
		"status": pilot.status.get_global_rect(),
		"horizon": pilot.horizon.get_global_rect(),
		"altimeter": pilot.altimeter.get_global_rect(),
		"view switch": pilot.switches.view_switch.get_global_rect(),
		"weapon switch": pilot.switches.weapon_switch.get_global_rect(),
		"radio": hud.radio_box().get_global_rect(),
	}
	var screen: Rect2 = Rect2(Vector2.ZERO, hud.get_viewport().get_visible_rect().size)
	var names: Array[String] = parts.keys()
	for i: int in names.size():
		assert_bool(parts[names[i]].has_area()).override_failure_message(names[i]).is_true()
		assert_bool(screen.intersects(parts[names[i]])).override_failure_message(names[i]).is_true()
		for j: int in range(i + 1, names.size()):
			var clash: bool = parts[names[i]].intersects(parts[names[j]])
			assert_bool(clash).override_failure_message("%s over %s" % [names[i], names[j]]).is_false()


func test_instruments_show_the_values_of_the_aircraft() -> void:
	_open(TEST_FLIGHT)
	var hud: CombatHud = _sandbox.get_node(^"CombatHud")
	var aircraft: Aircraft = _sandbox.aircraft
	aircraft.set_physics_process(false)
	aircraft.flight.throttle = 1.0
	aircraft.flight.vertical_speed = -12.0
	aircraft.flight.speed = 100.0
	hud.pilot_hud.gauge.refresh()
	hud.pilot_hud.status.refresh()
	assert_str(hud.pilot_hud.gauge.thrust_text()).is_equal("THRUST: 100%")
	assert_str(hud.pilot_hud.gauge.climb_text()).is_equal("CLIMB: -12 m/s")
	assert_str(hud.pilot_hud.status.speed_text()).is_equal("SPEED: 360 km/h")
	assert_str(hud.pilot_hud.status.height_text()).is_equal("120 m")
	assert_str(hud.pilot_hud.status.band_text()).is_equal("Band MID")
	assert_float(ThrustGauge.thrust_of(aircraft.definition, -1.0)).is_equal_approx(40.0 / 92.0, 0.001)
	assert_float(ThrustGauge.thrust_of(aircraft.definition, 0.0)).is_equal_approx(64.0 / 92.0, 0.001)
	assert_float(ThrustGauge.bar_x(0.0, 400.0)).is_equal(ThrustGauge.PAD)
	assert_float(ThrustGauge.bar_x(0.5, 400.0)).is_equal(200.0)
	assert_float(ThrustGauge.bar_x(2.0, 400.0)).is_equal(400.0 - ThrustGauge.PAD)


## M8-110: with segment physics the engine has the third dial at the left, and nothing stands in the middle of the
## lower edge, where the bombs fall.
func test_power_and_engine_of_the_segment_flight() -> void:
	SlimBuild.forces_new_flight = true
	_open(TEST_FLIGHT)
	var pilot: PilotHud = (_sandbox.get_node(^"CombatHud") as CombatHud).pilot_hud
	var engine: EngineDial = pilot.engine
	var aircraft: Aircraft = _sandbox.aircraft
	var plant: PowerPlant = aircraft.flight.airframe.power_plant()
	aircraft.set_physics_process(false)
	assert_bool(engine.visible).is_true()
	assert_bool(pilot.gauge.visible).is_false()
	plant.power = 0.5
	engine.refresh()
	assert_str(engine.power_text()).is_equal("50 %")
	assert_float(engine._hand.rotation).is_equal_approx(0.0, 0.01)
	assert_str(engine.turns_text).ends_with("RPM")
	assert_str(engine.state_text).starts_with(tr("HUD_ENGINE_ON"))
	plant.toggle()
	assert_str(EngineDial.state_of(plant)).starts_with(tr("HUD_ENGINE_OFF"))
	assert_that(EngineDial.lamp_of(plant)).is_equal(UiTheme.DANGER)
	plant.toggle()
	assert_str(EngineDial.state_of(plant)).starts_with(tr("HUD_ENGINE_START"))
	pilot.altimeter.refresh()
	assert_str(pilot.altimeter.climb_text()).starts_with("CLIMB")
	pilot.compact = true
	assert_bool(engine.visible).is_false()
	assert_bool(pilot.gauge.visible).is_false()


## M8-111: HP, speed and height stand under the radar, every weapon with its count on the plate of the armed one, and
## the corner beside the bomb sight is free.
func test_slim_version_has_one_column_under_the_radar() -> void:
	SlimBuild.forces_new_flight = true
	_open(MISSION)
	var pilot: PilotHud = _mission_hud().pilot_hud
	var switches: PilotSwitches = pilot.switches
	assert_object(switches.arms).is_same(pilot.status.ammo)
	assert_object(pilot.status.ammo.get_parent()).is_same(switches)
	var shown: bool = switches.photo_plate.visible
	for with_photo: bool in [false, true]:
		switches.photo_plate.visible = with_photo
		for screen: Vector2 in [Vector2(2520, 1080), Vector2(1920, 1080), Vector2(1728, 1080), Vector2(1440, 1080)]:
			pilot.set_anchors_preset(Control.PRESET_TOP_LEFT)
			pilot.size = screen
			pilot.place(Vector4.ZERO, 600.0, screen.x - 280.0)
			var label: String = "%s, photo %s" % [screen, with_photo]
			var radar: Rect2 = Rect2(pilot.map.position, pilot.map.size)
			var status: Rect2 = Rect2(pilot.status.position, pilot.status.size)
			var below: Rect2 = Rect2(switches.position, switches.size)
			assert_float(radar.end.y).override_failure_message(label).is_less(status.position.y + 10.0)
			assert_float(status.end.y).override_failure_message(label).is_less(below.position.y)
			assert_float(below.end.y).override_failure_message(label).is_less(screen.y)
			assert_float(status.position.x).is_equal_approx(below.position.x, 0.5)
			# The blast of a bomb is some 400 units wide in the middle.
			assert_float(below.position.x).override_failure_message(label).is_greater(screen.x * 0.5 + 300.0)
	switches.photo_plate.visible = shown


func test_slim_version_lights_the_armed_weapon_in_the_row() -> void:
	SlimBuild.forces_new_flight = true
	_open(TEST_FLIGHT)
	var switches: PilotSwitches = (_sandbox.get_node(^"CombatHud") as CombatHud).pilot_hud.switches
	var device: DeviceInputSource = auto_free(DeviceInputSource.new())
	switches.source = func() -> InputSource: return device
	_sandbox.aircraft.swap_definition(load(BOMBER) as AircraftDef)
	device.arm(DeviceInputSource.Weapon.SECOND)
	switches.refresh()
	assert_float(switches.arms._groups[3].modulate.a).is_equal(1.0)
	assert_float(switches.arms._groups[0].modulate.a).is_less(1.0)
	device.arm(DeviceInputSource.Weapon.GUNS)
	switches.refresh()
	assert_float(switches.arms._groups[0].modulate.a).is_equal(1.0)
	assert_float(switches.arms._groups[3].modulate.a).is_less(1.0)


func test_the_engine_dial_reads_its_scale_from_end_to_end() -> void:
	assert_float(EngineDial.hand_angle(0.0)).is_equal_approx(deg_to_rad(-135.0), 0.001)
	assert_float(EngineDial.hand_angle(1.0)).is_equal_approx(deg_to_rad(135.0), 0.001)
	assert_float(EngineDial.hand_angle(7.0)).is_equal_approx(deg_to_rad(135.0), 0.001)


func test_three_dials_fit_at_the_left_edge() -> void:
	SlimBuild.forces_new_flight = true
	_open(MISSION)
	var pilot: PilotHud = _mission_hud().pilot_hud
	await await_idle_frame()
	for screen: Vector2 in [Vector2(2520, 1080), Vector2(1920, 1080), Vector2(1728, 1080), Vector2(1440, 1080)]:
		pilot.set_anchors_preset(Control.PRESET_TOP_LEFT)
		pilot.size = screen
		pilot.place(Vector4.ZERO, 600.0, screen.x - 280.0)
		var above: float = PilotHud.COLUMN_TOP - 1.0
		for dial: Control in [pilot.horizon, pilot.altimeter, pilot.engine]:
			var place: Rect2 = Rect2(dial.position, dial.size * dial.scale)
			assert_float(place.position.y).is_greater(above)
			assert_float(place.end.x).is_less(screen.x * 0.2)
			above = place.end.y
		assert_float(above).is_less(screen.y)
		assert_float(pilot.horizon.scale.x).is_greater(0.9)


func test_places_of_the_instruments_on_wide_and_narrow_screens() -> void:
	_open(MISSION)
	var pilot: PilotHud = _mission_hud().pilot_hud
	await await_idle_frame()
	for screen: Vector2 in [Vector2(2520, 1080), Vector2(1920, 1080), Vector2(1728, 1080), Vector2(1440, 1080)]:
		pilot.set_anchors_preset(Control.PRESET_TOP_LEFT)
		pilot.size = screen
		pilot.place(Vector4.ZERO, 600.0, screen.x - 280.0)
		var gauge: Rect2 = Rect2(pilot.gauge.position, pilot.gauge.size)
		var left: float = screen.x + pilot.status.offset_left
		var switches: Rect2 = Rect2(pilot.switches.position, pilot.switches.size)
		assert_float(gauge.get_center().x).is_equal_approx(screen.x * 0.5, 1.0)
		assert_float(gauge.end.y).is_equal_approx(screen.y, 1.0)
		assert_float(gauge.end.x).override_failure_message(str(screen)).is_less(left)
		assert_float(switches.position.x).is_greater(screen.x * 0.5)
		assert_float(switches.position.y).is_greater(screen.y * 0.6)
		assert_bool(Rect2(Vector2.ZERO, screen).encloses(switches)).is_true()
		assert_float(pilot.horizon.position.x).is_less(screen.x * 0.1)
		assert_float(pilot.altimeter.position.y).is_greater(pilot.horizon.position.y + HorizonDial.SIDE)
		assert_float(pilot.altimeter.position.y + HorizonDial.SIDE).is_less(screen.y)


func test_dials_show_attitude_and_height() -> void:
	assert_vector(HorizonDial.attitude_of(20.0, -30.0)).is_equal_approx(Vector2(20.0, -30.0), Vector2.ONE * 0.01)
	# On the back in a loop: the nose is 60 degrees up again and the ball stands on its head.
	assert_vector(HorizonDial.attitude_of(120.0, 0.0)).is_equal_approx(Vector2(60.0, -180.0), Vector2.ONE * 0.01)
	assert_vector(HorizonDial.attitude_of(300.0, 0.0)).is_equal_approx(Vector2(-60.0, 0.0), Vector2.ONE * 0.01)
	assert_float(AltimeterDial.hand_angle(250.0)).is_equal_approx(PI * 0.5, 0.001)
	assert_float(AltimeterDial.hand_angle(1250.0)).is_equal_approx(PI * 0.5, 0.001)
	_open(TEST_FLIGHT)
	var pilot: PilotHud = (_sandbox.get_node(^"CombatHud") as CombatHud).pilot_hud
	var aircraft: Aircraft = _sandbox.aircraft
	aircraft.set_physics_process(false)
	aircraft.flight.pitch = 10.0
	aircraft.flight.bank = 25.0
	aircraft.flight.position.y = 183.0
	pilot.horizon.refresh()
	pilot.altimeter.refresh()
	assert_float(pilot.horizon.pitch).is_equal_approx(10.0, 0.01)
	assert_float(pilot.horizon.roll).is_equal_approx(25.0, 0.01)
	# Climbing moves the horizon line below the symbol.
	assert_float(pilot.horizon._ball.position.y).is_greater(HorizonDial.SIDE * 0.5)
	assert_str(pilot.altimeter.value_text()).is_equal("180 m")


func test_weapon_switch_goes_round_the_weapons_of_the_aircraft() -> void:
	_open(TEST_FLIGHT)
	var switches: PilotSwitches = (_sandbox.get_node(^"CombatHud") as CombatHud).pilot_hud.switches
	var device: DeviceInputSource = auto_free(DeviceInputSource.new())
	switches.source = func() -> InputSource: return device
	var aircraft: Aircraft = _sandbox.aircraft
	aircraft.swap_definition(load(FIGHTER) as AircraftDef)
	var press: InputEventAction = InputEventAction.new()
	press.action = InputActions.WEAPON
	press.pressed = true
	var seen: Array[DeviceInputSource.Weapon] = []
	for i: int in PilotSwitches.carried(aircraft).size():
		switches.weapon_switch._unhandled_input(press)
		seen.append(device.armed)
	assert_int(seen[0]).is_equal(DeviceInputSource.Weapon.SECOND)
	assert_int(seen[-1]).is_equal(DeviceInputSource.Weapon.GUNS)
	device.arm(DeviceInputSource.Weapon.SECOND)
	switches.refresh()
	assert_str(switches.weapon_switch.value).ends_with(str(aircraft.missile_launcher.ammo_left))
	# The last missile is gone: the fire button is back on the guns, and the switch passes the empty weapon (M8-74).
	aircraft.missile_launcher.ammo_left = 0
	switches.refresh()
	assert_int(device.armed).is_equal(DeviceInputSource.Weapon.GUNS)
	assert_bool(switches.weapon_switch.is_spent).is_false()
	switches.switch_weapon()
	assert_int(device.armed).is_not_equal(DeviceInputSource.Weapon.SECOND)


func test_weapon_plate_names_the_guns_again_after_the_flares() -> void:
	_open(TEST_FLIGHT)
	var switches: PilotSwitches = (_sandbox.get_node(^"CombatHud") as CombatHud).pilot_hud.switches
	var device: DeviceInputSource = auto_free(DeviceInputSource.new())
	switches.source = func() -> InputSource: return device
	_sandbox.aircraft.swap_definition(load("res://content/aircraft/blue_kestrel_t1.tres") as AircraftDef)
	switches.refresh()
	var guns: String = switches.weapon_switch.value
	device.arm(DeviceInputSource.Weapon.SPECIAL)
	switches.refresh()
	assert_str(switches.weapon_switch.value).is_not_equal(guns)
	device.arm(DeviceInputSource.Weapon.GUNS)
	switches.refresh()
	assert_str(switches.weapon_switch.value).is_equal(guns)


func test_view_key_switches_exactly_once() -> void:
	_open(MISSION)
	await await_idle_frame()
	var press: InputEventAction = InputEventAction.new()
	press.action = InputActions.VIEW
	press.pressed = true
	get_viewport().push_input(press)
	assert_bool(_menu().looks_ahead()).is_false()
	assert_str(_mission_hud().pilot_hud.switches.view_switch.value).is_equal("ABOVE")
	get_viewport().push_input(press)
	assert_bool(_menu().looks_ahead()).is_true()


func test_compass_bearings_and_marks() -> void:
	assert_float(CompassBand.bearing(Vector2.ZERO, 0.0, Vector2(0, -100))).is_equal_approx(0.0, 0.01)
	assert_float(CompassBand.bearing(Vector2.ZERO, 0.0, Vector2(100, 0))).is_equal_approx(90.0, 0.01)
	assert_float(CompassBand.bearing(Vector2.ZERO, 90.0, Vector2(0, -100))).is_equal_approx(-90.0, 0.01)
	assert_float(CompassBand.bearing(Vector2.ZERO, 350.0, Vector2(17.63, -100))).is_equal_approx(20.0, 0.1)
	_open(DOGFIGHT)
	var hud: CombatHud = _sandbox.get_node(^"CombatHud")
	var compass: CompassBand = hud.pilot_hud.compass
	hud.contacts.objective_points[&"east"] = hud.contacts.player_ground() + Vector2(1500.0, 0.0)
	compass._process(0.2)
	var enemies: int = 0
	var labels: PackedStringArray = []
	for mark: Array in compass.marks:
		if mark[1] == HudContacts.color(HudContacts.Kind.ENEMY):
			enemies += 1
		else:
			var text: String = mark[2]
			var direction: float = mark[0]
			labels.append(text)
			assert_float(direction).is_equal_approx(90.0, 0.5)
	assert_int(enemies).is_equal((_sandbox.get_node(^"DogfightDirector") as DogfightDirector).enemies.size())
	assert_array(labels).contains_exactly(["1.5km"])


func test_compass_labels_move_apart_or_disappear() -> void:
	var taken: Array[Vector2] = []
	assert_float(CompassBand.free_shift(0.0, 40.0, taken, 300.0)).is_equal(0.0)
	taken.append(Vector2(-40.0, 40.0))
	assert_float(absf(CompassBand.free_shift(5.0, 40.0, taken, 300.0))).is_between(70.0, 100.0)
	taken.append(Vector2(-300.0, 300.0))
	assert_bool(is_inf(CompassBand.free_shift(0.0, 40.0, taken, 300.0))).is_true()


func test_map_is_north_up_and_the_photograph_covers_the_area() -> void:
	_open(DOGFIGHT)
	var map: MapScope = (_sandbox.get_node(^"CombatHud") as CombatHud).pilot_hud.map
	assert_float(map._up_heading()).is_equal(0.0)
	assert_object(map.photo).is_null()
	var bounds: MissionBoundsDef = _sandbox.aircraft.flight.bounds
	var area: Rect2 = MapPhoto.area_of(bounds)
	assert_float(area.size.x).is_equal(area.size.y)
	assert_bool(area.encloses(bounds.rect().grow(MapPhoto.MARGIN_M - 1.0))).is_true()
	var camera: Camera3D = _sandbox.camera_rig.camera
	assert_float(MapScope.view_angle(camera, Vector2(100, 100))).is_equal_approx(camera.fov, 0.01)
	assert_float(MapScope.view_angle(camera, Vector2(200, 100))).is_greater(camera.fov)


func test_sight_label_names_the_weapon_and_the_nearest_objective() -> void:
	_open(TEST_FLIGHT)
	var hud: CombatHud = _sandbox.get_node(^"CombatHud")
	var label: SightLabel = hud.pilot_hud.sight_label
	hud.contacts.objective_points[&"far"] = hud.contacts.player_ground() + Vector2(0.0, 900.0)
	hud.contacts.objective_points[&"near"] = hud.contacts.player_ground() + Vector2(0.0, 180.0)
	label.refresh()
	assert_str(label.state_line).is_equal("MISSILES: NO TARGET")
	assert_str(label.target_line).is_equal("TASK: POINT 2 (180m)")
	_sandbox.aircraft.missile_launcher.ammo_left = 0
	label.refresh()
	assert_str(label.state_line).is_equal("GUNS: READY")
	assert_str(SightLabel.name_of(_sandbox.aircraft.combat_target)).is_not_empty()


func test_objective_text_on_glass() -> void:
	assert_str(HudObjectiveTracker.glass_text("▸ Photograph the fords  0/4")).is_equal("Photograph the fords: 0 / 4")
	assert_str(HudObjectiveTracker.glass_text("▸ ★ Shoot down the drone")).is_equal("Shoot down the drone")
	assert_str(HudObjectiveTracker.glass_text("✓ Hold the ford")).is_equal("✓ Hold the ford")


func test_test_flight_shows_its_line_and_no_enemies() -> void:
	_open(TEST_FLIGHT)
	var hud: CombatHud = _sandbox.get_node(^"CombatHud")
	assert_array(hud.status_lines()).contains_exactly(["Free flight: practise at will"])
	assert_array(hud.contacts.units).is_empty()
	assert_bool(_menu().looks_ahead()).is_true()


func test_assist_switch_tells_when_the_autopilot_takes_over() -> void:
	_open(TEST_FLIGHT)
	var switches: PilotSwitches = (_sandbox.get_node(^"CombatHud") as CombatHud).pilot_hud.switches
	var flight: FlightModel = switches.aircraft.flight
	switches.aircraft.last_intent.assist = false
	flight.airframe.is_automatic = false
	switches.refresh()
	assert_str(switches.assist_switch.value).is_equal(tr("HUD_ASSIST_OFF"))
	flight.airframe.is_automatic = true
	switches.refresh()
	assert_str(switches.assist_switch.value).is_equal(tr("HUD_ASSIST_RESCUE"))
	switches.aircraft.last_intent.assist = true
	switches.refresh()
	assert_str(switches.assist_switch.value).is_equal(tr("HUD_ASSIST_ON"))
