# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Push of the engine as the pilot feels it (M8-88).
extends GdUnitTestSuite

const DT: float = 1.0 / 60.0


func _plant() -> PowerPlant:
	var def: AircraftDef = FlightCases.definition("blue_fighter_t1")
	var shape: AirframeDef = def.flight_profile.airframe(def.airframe)
	return PowerPlant.new(shape, AirframeSizing.new(def, shape, def.flight_profile), def.cruise_speed, def.max_speed)


func test_a_new_push_is_felt_and_fades() -> void:
	var feel: EngineFeel = EngineFeel.new()
	var plant: PowerPlant = _plant()
	var weight: float = plant.weight()
	plant.thrust = 0.0
	feel.update(plant, weight, DT)
	assert_float(feel.surge).is_equal(0.0)
	plant.thrust = weight * 0.4
	for i: int in 15:
		feel.update(plant, weight, DT)
	assert_float(feel.surge).is_greater(0.2)
	for i: int in 600:
		feel.update(plant, weight, DT)
	assert_float(feel.surge).is_equal_approx(0.0, 0.01)
	plant.thrust = 0.0
	for i: int in 15:
		feel.update(plant, weight, DT)
	assert_float(feel.surge).is_less(-0.2)


func test_the_engine_catches_once() -> void:
	var feel: EngineFeel = EngineFeel.new()
	var plant: PowerPlant = _plant()
	plant.settle(1.0, 40.0, 1.225)
	plant.toggle()
	feel.update(plant, plant.weight(), DT)
	plant.toggle()
	var caught: int = 0
	for i: int in 300:
		plant.measure(40.0, 1.225)
		plant.step(1.0, 40.0, 1.225, DT)
		feel.update(plant, plant.weight(), DT)
		caught += int(feel.has_caught)
	assert_int(caught).is_equal(1)
