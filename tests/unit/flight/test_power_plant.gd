# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Engine and propeller of the segment physics (M8-86, docs/17-flight-physics.md §4).
extends GdUnitTestSuite

const DENSITY: float = PowerPlant.SEA_LEVEL_DENSITY
const DT: float = 1.0 / 120.0
## Every engine kind and number of propellers.
const AIRCRAFT: Array[String] = [
	"blue_biplane_t1", "blue_fighter_t1", "blue_stork_t1", "blue_condor_t1", "blue_bomber_t3", "red_fighter_t3"
]


func test_the_lever_opens_the_power_from_nothing_to_full() -> void:
	for id: String in AIRCRAFT:
		var def: AircraftDef = FlightCases.definition(id)
		var last: float = -INF
		for lever: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
			var plant: PowerPlant = _plant(def)
			_run(plant, lever, def.cruise_speed, 20.0)
			assert_float(plant.thrust).override_failure_message("%s at %.2f" % [id, lever]).is_greater(last)
			last = plant.thrust
		var idle: PowerPlant = _plant(def)
		_run(idle, 0.0, def.cruise_speed, 20.0)
		assert_float(idle.thrust).override_failure_message("%s idles" % id).is_less(last * 0.1)
		assert_bool(idle.is_running()).is_true()


func test_a_stopped_engine_only_brakes_and_starts_again() -> void:
	for id: String in AIRCRAFT:
		var def: AircraftDef = FlightCases.definition(id)
		var plant: PowerPlant = _plant(def)
		_run(plant, 1.0, def.cruise_speed, 10.0)
		var turning: float = plant.rpm()
		plant.toggle()
		assert_bool(plant.is_running()).is_false()
		_run(plant, 1.0, def.cruise_speed, 15.0)
		assert_float(plant.thrust).override_failure_message("%s brakes" % id).is_less(0.0)
		assert_float(plant.rpm()).override_failure_message("%s slows down" % id).is_less(turning * 0.75)
		plant.toggle()
		_run(plant, 1.0, def.cruise_speed, 20.0)
		assert_bool(plant.is_running()).override_failure_message("%s runs again" % id).is_true()
		assert_float(plant.rpm()).is_equal_approx(turning, turning * 0.03)


func test_the_wind_turns_a_dead_propeller_faster_in_a_dive() -> void:
	var def: AircraftDef = FlightCases.definition("blue_fighter_t1")
	var last: float = 0.0
	# In a glide the compression holds the blades still, a dive turns them again.
	var glide: PowerPlant = _plant(def)
	glide.toggle()
	_run(glide, 0.0, def.min_speed * 1.4, 20.0)
	assert_float(glide.rpm()).is_equal(0.0)
	for share: float in [1.1, 1.4]:
		var plant: PowerPlant = _plant(def)
		plant.toggle()
		_run(plant, 0.0, def.max_speed * share, 20.0)
		assert_float(plant.rpm()).is_greater(last)
		last = plant.rpm()


func test_the_idle_stop_of_the_lever_stops_the_propeller() -> void:
	var def: AircraftDef = FlightCases.definition("blue_fighter_t1")
	var plant: PowerPlant = _plant(def)
	plant.follow_lever(0.3)
	assert_bool(plant.is_running()).is_true()
	plant.follow_lever(0.0)
	assert_bool(plant.is_running()).is_false()
	_run(plant, 0.0, def.cruise_speed * 0.9, 12.0)
	assert_float(plant.rpm()).is_equal(0.0)
	assert_float(plant.thrust).is_less(-200.0)
	plant.follow_lever(0.5)
	assert_bool(plant.is_starting()).is_true()
	_run(plant, 0.5, def.cruise_speed * 0.9, 6.0)
	assert_bool(plant.is_running()).is_true()
	assert_float(plant.thrust).is_greater(500.0)
	# The switch goes before the lever.
	plant.toggle()
	plant.follow_lever(1.0)
	assert_bool(plant.is_starting() or plant.is_running()).is_false()


func test_a_propeller_gives_less_thrust_the_faster_it_flies() -> void:
	var def: AircraftDef = FlightCases.definition("blue_fighter_t1")
	var plant: PowerPlant = _plant(def)
	var last: float = INF
	for speed: float in [def.min_speed, def.cruise_speed, def.max_speed]:
		var push: float = plant.full_thrust(speed, DENSITY)
		assert_float(push).is_between(1.0, last - 1.0)
		last = push


func test_a_packed_engine_runs_on_the_same_way() -> void:
	for id: String in AIRCRAFT:
		var def: AircraftDef = FlightCases.definition(id)
		var one: PowerPlant = _plant(def)
		_run(one, 0.8, def.cruise_speed, 3.0)
		one.toggle()
		_run(one, 0.8, def.cruise_speed, 1.0)
		one.toggle()
		_run(one, 0.8, def.cruise_speed, 0.5)
		var state: PackedFloat32Array = one.pack()
		assert_int(state.size()).is_equal(PowerPlant.STATE_SIZE)
		var other: PowerPlant = _plant(def)
		other.restore(state)
		_run(one, 0.8, def.cruise_speed, 6.0)
		_run(other, 0.8, def.cruise_speed, 6.0)
		assert_float(other.rpm()).override_failure_message(id).is_equal_approx(one.rpm(), 0.5)
		assert_bool(other.is_running()).is_equal(one.is_running())


func test_the_switch_of_the_pilot_turns_a_flight_into_a_glide() -> void:
	var rig: FlightRig = FlightRig.new(FlightCases.definition("blue_fighter_t1"))
	var press: ControlIntent = FlightRig.manual(0.0, 0.0)
	press.engine_switch = true
	rig.flight.step(press, FlightRig.DT)
	assert_bool(rig.physics.power_plant().is_running()).is_false()
	var height: float = rig.flight.position.y
	rig.fly(FlightRig.manual(0.0, 0.0), 20.0)
	assert_float(rig.flight.position.y).is_less(height - 20.0)
	assert_float(rig.flight.speed).is_greater(rig.def.min_speed * 0.7)
	rig.flight.step(press, FlightRig.DT)
	rig.fly(FlightRig.manual(0.0, 0.0), 6.0)
	assert_bool(rig.physics.power_plant().is_running()).is_true()


func _plant(def: AircraftDef) -> PowerPlant:
	var shape: AirframeDef = def.flight_profile.airframe(def.airframe)
	var sizing: AirframeSizing = AirframeSizing.new(def, shape, def.flight_profile)
	var plant: PowerPlant = PowerPlant.new(shape, sizing, def.cruise_speed, def.max_speed)
	plant.settle(0.5, def.cruise_speed, DENSITY)
	return plant


func _run(plant: PowerPlant, lever: float, speed: float, seconds: float) -> void:
	for i: int in roundi(seconds / DT):
		plant.measure(speed, DENSITY)
		plant.step(lever, speed, DENSITY, DT)
	plant.measure(speed, DENSITY)


## Out of a glide the engine has to be felt at once (M8-88): no braking blades after the start, full thrust in 2 s.
func test_an_engine_catches_quickly_and_pulls() -> void:
	for id: String in ["blue_biplane_t1", "blue_fighter_t1", "red_fighter_t1"]:
		var def: AircraftDef = FlightCases.definition(id)
		var speed: float = 37.5
		var plant: PowerPlant = _plant(def)
		plant.toggle()
		_run(plant, 0.0, speed, 15.0)
		var brake: float = plant.thrust
		plant.toggle()
		_run(plant, 1.0, speed, 1.0)
		assert_bool(plant.is_running()).override_failure_message("%s runs" % id).is_true()
		assert_float(plant.thrust).override_failure_message("%s pulls after 1 s" % id).is_greater(plant.weight() * 0.1)
		_run(plant, 1.0, speed, 1.0)
		assert_float(plant.thrust).override_failure_message("%s pulls after 2 s" % id).is_greater(plant.weight() * 0.3)
		assert_float(brake).is_less(0.0)


func test_standing_blades_lie_across_the_wind() -> void:
	var def: AircraftDef = FlightCases.definition("blue_fighter_t1")
	var plant: PowerPlant = _plant(def)
	plant.toggle()
	_run(plant, 0.0, def.cruise_speed, 15.0)
	assert_float(plant.rpm()).is_equal(0.0)
	assert_float(plant.blade).is_equal_approx(PowerPlant.STANDING_BLADE, 0.01)
	assert_float(plant.thrust).is_less(-plant.weight() * 0.03)
