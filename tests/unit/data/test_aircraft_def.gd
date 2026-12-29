# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

const FIGHTER_PATH: String = "res://content/aircraft/blue_fighter_t1.tres"
const BANDS_PATH: String = "res://content/flight/altitude_bands.tres"


func _fighter() -> AircraftDef:
	# Duplicate so tests that mutate fields never touch the cached shared resource.
	var def: AircraftDef = load(FIGHTER_PATH)
	return def.duplicate()


func test_fighter_resource_loads_and_is_valid() -> void:
	var def: AircraftDef = load(FIGHTER_PATH)
	assert_object(def).is_not_null()
	assert_str(String(def.id)).is_equal("blue_fighter_t1")
	assert_int(def.role).is_equal(AircraftDef.Role.FIGHTER)
	assert_float(def.max_speed).is_equal(92.0)
	assert_float(def.band_change_time).is_equal(1.1)
	assert_array(Array(def.validate())).is_empty()


func test_min_speed_above_max_speed_is_rejected() -> void:
	var def: AircraftDef = _fighter()
	def.min_speed = 130.0
	var errors: PackedStringArray = def.validate()
	assert_bool(errors.size() > 0).is_true()
	assert_str(" | ".join(errors)).contains("min_speed")


func test_cruise_outside_speed_range_is_rejected() -> void:
	var def: AircraftDef = _fighter()
	def.cruise_speed = 200.0
	assert_str(" | ".join(def.validate())).contains("cruise_speed")


func test_non_positive_values_are_rejected() -> void:
	var def: AircraftDef = _fighter()
	def.max_turn_rate = 0.0
	def.max_hp = 0
	def.band_change_time = 0.0
	def.id = &""
	var joined: String = " | ".join(def.validate())
	assert_str(joined).contains("max_turn_rate")
	assert_str(joined).contains("max_hp")
	assert_str(joined).contains("band_change_time")
	assert_str(joined).contains("id must not be empty")


func test_band_limits_are_checked() -> void:
	var def: AircraftDef = _fighter()
	def.min_band = AltitudeBand.Band.MID
	def.start_band = AltitudeBand.Band.LOW
	assert_str(" | ".join(def.validate())).contains("start_band")
	def.max_band = AltitudeBand.Band.LOW
	assert_str(" | ".join(def.validate())).contains("min_band must be <= max_band")


func test_ammo_without_weapon_is_rejected() -> void:
	var def: AircraftDef = _fighter()
	def.secondary_weapon_id = &""
	assert_str(" | ".join(def.validate())).contains("secondary_ammo")


func test_turn_rate_limit_is_max_at_cruise_and_scaled_elsewhere() -> void:
	var def: AircraftDef = _fighter()
	var full: float = def.max_turn_rate
	assert_float(def.turn_rate_limit(def.cruise_speed)).is_equal_approx(full, 1e-4)
	assert_float(def.turn_rate_limit(def.min_speed)).is_equal_approx(full * 0.8, 1e-4)
	assert_float(def.turn_rate_limit(def.max_speed)).is_equal_approx(full * 0.7, 1e-4)
	# Halfway between cruise and max: 1.0 -> 0.7 => 0.85.
	assert_float(def.turn_rate_limit(78.0)).is_equal_approx(full * 0.85, 1e-4)
	# Out-of-range speeds are clamped.
	assert_float(def.turn_rate_limit(500.0)).is_equal_approx(full * 0.7, 1e-4)
	assert_float(def.turn_rate_limit(0.0)).is_equal_approx(full * 0.8, 1e-4)


func test_turn_factor_degenerate_ranges_do_not_divide_by_zero() -> void:
	var def: AircraftDef = _fighter()
	def.min_speed = 80.0
	def.cruise_speed = 80.0
	def.max_speed = 80.0
	assert_float(def.turn_factor(80.0)).is_equal(1.0)


func test_altitude_bands_resource() -> void:
	var bands: AltitudeBandsDef = load(BANDS_PATH)
	assert_object(bands).is_not_null()
	assert_array(Array(bands.validate())).is_empty()
	assert_float(bands.height_of(AltitudeBand.Band.LOW)).is_equal(30.0)
	assert_float(bands.height_of(AltitudeBand.Band.MID)).is_equal(120.0)
	assert_float(bands.height_of(AltitudeBand.Band.HIGH)).is_equal(300.0)


func test_altitude_bands_order_is_validated() -> void:
	var bands: AltitudeBandsDef = AltitudeBandsDef.new()
	bands.mid_height = 20.0
	assert_str(" | ".join(bands.validate())).contains("mid_height")


func test_altitude_band_helpers() -> void:
	assert_int(AltitudeBand.step(AltitudeBand.Band.LOW, -1)).is_equal(AltitudeBand.Band.LOW)
	assert_int(AltitudeBand.step(AltitudeBand.Band.LOW, 1)).is_equal(AltitudeBand.Band.MID)
	assert_int(AltitudeBand.step(AltitudeBand.Band.HIGH, 1)).is_equal(AltitudeBand.Band.HIGH)
	assert_int(AltitudeBand.step(AltitudeBand.Band.MID, 5)).is_equal(AltitudeBand.Band.HIGH)
	assert_int(AltitudeBand.distance(AltitudeBand.Band.LOW, AltitudeBand.Band.HIGH)).is_equal(2)
	assert_str(AltitudeBand.name_of(AltitudeBand.Band.MID)).is_equal("MID")
	assert_bool(AltitudeBand.is_valid(3)).is_false()


func test_team_hostility() -> void:
	assert_bool(Team.is_hostile(Team.Faction.BLUE, Team.Faction.RED)).is_true()
	assert_bool(Team.is_hostile(Team.Faction.BLUE, Team.Faction.BLUE)).is_false()
	assert_bool(Team.is_hostile(Team.Faction.RED, Team.Faction.NEUTRAL)).is_false()


func test_loadouts_apply_to_a_copy_and_validate() -> void:
	var bomber: AircraftDef = load("res://content/aircraft/blue_bomber_t1.tres")
	assert_array(bomber.loadout_ids()).contains_exactly(
		[&"bomber_t1_standard", &"bomber_t1_heavy", &"bomber_t1_gunship"]
	)
	var heavy: AircraftDef = bomber.with_loadout(&"bomber_t1_heavy")
	assert_object(heavy).is_not_same(bomber)
	assert_int(heavy.secondary_ammo).is_equal(20)
	assert_int(heavy.special_charges).is_equal(0)
	assert_str(String(heavy.id)).is_equal("blue_bomber_t1")
	assert_int(bomber.secondary_ammo).is_equal(14)
	assert_object(bomber.with_loadout(&"")).is_same(bomber)
	assert_object(bomber.with_loadout(&"unknown")).is_same(bomber)
	var bad: AircraftDef = bomber.duplicate()
	var dup: LoadoutDef = LoadoutDef.new()
	dup.id = &"bomber_t1_heavy"
	dup.name_key = &"K"
	var empty: LoadoutDef = LoadoutDef.new()
	empty.secondary_ammo = 3
	bad.loadouts = [bomber.loadouts[0], bomber.loadouts[1], dup, empty]
	var errors: PackedStringArray = bad.validate()
	assert_bool(" ".join(errors).contains("duplicate loadout id")).is_true()
	assert_bool(" ".join(errors).contains("id must not be empty")).is_true()


func test_unlocks_tier_one_by_default() -> void:
	var t1: AircraftDef = load("res://content/aircraft/blue_fighter_t1.tres")
	var t2: AircraftDef = t1.duplicate()
	t2.id = &"t2"
	t2.tier = 2
	var unlocks: AircraftUnlocks = AircraftUnlocks.defaults()
	assert_bool(unlocks.is_unlocked(t1)).is_true()
	assert_bool(unlocks.is_unlocked(t2)).is_false()
	assert_bool(AircraftUnlocks.from_param(["t2"]).is_unlocked(t2)).is_true()
	assert_bool(AircraftUnlocks.from_param("t2").is_unlocked(t2)).is_false()
	var mission: MissionDef = MissionDef.new()
	mission.allowed_aircraft = [t2, t1]
	assert_object(unlocks.selectable(mission)[0]).is_same(t1)
	assert_object(unlocks.recommended(mission)).is_same(t1)
	assert_array(unlocks.selectable(mission)).not_contains([t2])


## The player may fly everything they own in every mission; the mission only recommends (M8-30).
func test_unlocked_aircraft_are_free_to_choose() -> void:
	assert_array(AircraftUnlocks.roster().validate()).is_empty()
	assert_int(AircraftUnlocks.roster().aircraft.size()).is_equal(15)
	var mission: MissionDef = load("res://content/missions/m01/mission.tres")
	var ids: Array[StringName] = []
	for def: AircraftDef in AircraftUnlocks.defaults().selectable(mission):
		ids.append(def.id)
	(
		assert_array(ids)
		. contains_exactly(
			[
				&"blue_scout_t1",
				&"blue_fighter_t1",
				&"blue_biplane_t1",
				&"blue_falcon_t1",
				&"blue_goshawk_t1",
				&"blue_stork_t1",
				&"blue_bomber_t1",
				&"blue_condor_t1",
				&"blue_kestrel_t1",
			]
		)
	)
	ids.clear()
	for def: AircraftDef in AircraftUnlocks.from_param(["blue_bomber_t3"]).selectable(mission):
		ids.append(def.id)
	assert_array(ids).contains([&"blue_bomber_t3"])
	assert_array(ids).not_contains([&"blue_scout_t3"])


func test_every_bomber_loadout_has_forward_guns() -> void:
	for tier: int in [1, 2, 3]:
		var bomber: AircraftDef = load("res://content/aircraft/blue_bomber_t%d.tres" % tier)
		for loadout_id: StringName in bomber.loadout_ids():
			assert_str(String(bomber.with_loadout(loadout_id).primary_weapon_id)).is_not_empty()
		assert_str(String(bomber.primary_weapon_id)).is_equal("twin_mg")
		var gunship: AircraftDef = bomber.with_loadout(bomber.gun_loadout_id())
		assert_str(String(gunship.primary_weapon_id)).is_equal("quad_mg")
		assert_int(gunship.secondary_ammo).is_less(bomber.secondary_ammo)
		assert_array(gunship.validate()).is_empty()
		# The first loadout is the aircraft as it is defined.
		var standard: AircraftDef = bomber.with_loadout(bomber.loadout_ids()[0])
		assert_int(standard.secondary_ammo).is_equal(bomber.secondary_ammo)
		assert_int(standard.special_charges).is_equal(bomber.special_charges)
	(
		assert_str(String(AircraftUnlocks.find(AircraftUnlocks.roster().aircraft, &"blue_fighter_t1").gun_loadout_id()))
		. is_empty()
	)
