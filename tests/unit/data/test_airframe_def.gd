# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Airframes and the figures that are solved from them (M8-83, docs/17-flight-physics.md §3).
extends GdUnitTestSuite

const FOLDER: String = "res://content/aircraft/"


func test_every_aircraft_has_a_valid_airframe() -> void:
	var count: int = 0
	for file: String in DirAccess.get_files_at(FOLDER):
		var def: AircraftDef = load(FOLDER + file.trim_suffix(".remap")) as AircraftDef
		if def == null or def.airframe == null:
			continue
		count += 1
		assert_array(def.airframe.validate()).is_empty()
	assert_int(count).is_equal(30)


func test_a_broken_airframe_is_reported() -> void:
	var shape: AirframeDef = AirframeDef.new()
	assert_array(shape.validate()).is_empty()
	shape.wing_area = 0.0
	assert_array(shape.validate()).is_not_empty()
	shape = AirframeDef.new()
	shape.elevator_up_deg = 0.0
	assert_array(shape.validate()).is_not_empty()
	shape = AirframeDef.new()
	shape.control_rate_deg_s = NAN
	assert_array(shape.validate()).is_not_empty()


func test_the_equations_give_the_sheet_back() -> void:
	var def: AircraftDef = load(FOLDER + "blue_fighter_t1.tres") as AircraftDef
	var sizing: AirframeSizing = AirframeSizing.new(def, def.flight_profile.airframe(def.airframe), def.flight_profile)
	# Thrust and drag meet at the top speed; the wing at its critical angle carries the hardest turn at cruising speed.
	assert_float(sizing.level_drag(def.max_speed)).is_equal_approx(sizing.top_thrust, 1.0)
	var q: float = 0.5 * AirframeSizing.SEA_LEVEL_DENSITY * def.cruise_speed * def.cruise_speed
	var lift: float = q * sizing.area * def.flight_profile.lift_max
	assert_float(lift / (sizing.mass * AirframeSizing.GRAVITY)).is_equal_approx(sizing.load_limit, 0.01)
	assert_float(sizing.mass).is_greater(0.0)
	assert_float(minf(sizing.inertia.x, minf(sizing.inertia.y, sizing.inertia.z))).is_greater(0.0)
