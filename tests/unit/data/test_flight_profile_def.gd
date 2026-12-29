# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Real scale profiles of the crewed aircraft (M8-84, docs/17-flight-physics.md §8).
extends GdUnitTestSuite

const FOLDER: String = "res://content/flight/profiles/"


func test_every_crewed_aircraft_has_its_own_profile_and_no_drone_has_one() -> void:
	var crewed: PackedStringArray = PackedStringArray()
	for id: String in FlightCases.all_entries():
		var def: AircraftDef = FlightCases.definition(id)
		assert_object(def).override_failure_message(id).is_not_null()
		if def.is_drone:
			assert_object(def.flight_profile).override_failure_message(id).is_null()
			continue
		crewed.append(id + ".tres")
		assert_str(def.flight_profile.aircraft_id).is_equal(id)
		assert_array(def.flight_profile.validate()).override_failure_message(id).is_empty()
		assert_int(def.flight_profile.status).is_not_equal(FlightProfileDef.Status.PROPOSED)
	var files: PackedStringArray = PackedStringArray()
	for file: String in DirAccess.get_files_at(FOLDER):
		files.append(file.trim_suffix(".remap"))
	assert_int(crewed.size()).is_equal(30)
	files.sort()
	crewed.sort()
	assert_array(files).is_equal(crewed)


func test_masses_and_polars_are_those_of_the_specification() -> void:
	for id: String in FlightCases.all_entries():
		var profile: FlightProfileDef = FlightCases.definition(id).flight_profile
		if profile == null:
			continue
		var data: Dictionary = FlightCases.all_entries()[id]["seed"]
		for pair: Array in [
			[profile.mass, data["mass_kg_effective"]],
			[profile.wing_area(), data["area_m2_effective"]],
			[profile.mean_chord(), data["mean_chord_m_effective"]],
			[profile.lift_max, data["cl_max"]],
			[profile.drag_zero, data["cd0"]],
			[profile.drag_induced, data["induced_drag_k"]],
		]:
			var mine: float = pair[0]
			var wanted: float = pair[1]
			assert_float(mine).override_failure_message(id).is_equal_approx(wanted, wanted * 0.0005)


func test_impossible_profiles_are_refused() -> void:
	var good: FlightProfileDef = FlightProfileDef.new()
	good.aircraft_id = &"x"
	assert_array(good.validate()).is_empty()
	for change: Array in [
		[&"mass", -1.0],
		[&"mass", NAN],
		[&"inertia", Vector3(1.0, 1.0, 5.0)],
		[&"pitch_by_attack", 0.2],
		[&"roll_by_aileron", 0.0],
		[&"drag_zero", 0.0],
		[&"elevator_up_deg", 60.0],
		[&"elevator_gearing", 1.0],
		[&"aircraft_id", &""],
	]:
		var bad: FlightProfileDef = good.duplicate() as FlightProfileDef
		var name: StringName = change[0]
		bad.set(name, change[1])
		assert_array(bad.validate()).override_failure_message(name).is_not_empty()


func test_a_profile_of_another_aircraft_is_refused() -> void:
	var def: AircraftDef = FlightCases.definition("blue_fighter_t1").duplicate() as AircraftDef
	def.flight_profile = FlightCases.definition("red_fighter_t1").flight_profile
	assert_str("; ".join(def.validate())).contains("flight_profile belongs to red_fighter_t1")
