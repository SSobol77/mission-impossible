# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

const AA: String = "res://content/units/red_aa_gun.tres"
const FUEL_TANK: String = "res://content/units/red_fuel_tank.tres"


func _aa() -> GroundUnitDef:
	return (load(AA) as GroundUnitDef).duplicate()


func test_red_aa_gun_matches_balance_sheet() -> void:
	# docs/04-aircraft-units.md §3: Light AA gun 80 HP, flak 2.5 dmg past armour, 3 rps, 500 m, LOW/MID.
	var def: GroundUnitDef = load(AA)
	assert_array(Array(def.validate())).is_empty()
	assert_int(def.max_hp).is_equal(80)
	assert_int(def.team).is_equal(Team.Faction.RED)
	var flak: WeaponDef = load("res://content/weapons/flak_gun.tres")
	assert_array(Array(flak.validate())).is_empty()
	assert_float(flak.damage).is_equal(2.5)
	assert_float(flak.fire_rate).is_equal(3.0)
	assert_float(flak.range_m).is_equal(500.0)
	assert_bool(flak.can_hit_band(AltitudeBand.Band.LOW, AltitudeBand.Band.HIGH)).is_false()
	assert_bool(flak.can_hit_band(AltitudeBand.Band.LOW, AltitudeBand.Band.MID)).is_true()


func test_aim_error_decreases_with_difficulty() -> void:
	var def: GroundUnitDef = _aa()
	assert_float(def.aim_error_for(Difficulty.Level.RECRUIT)).is_greater(def.aim_error_for(Difficulty.Level.PILOT))
	assert_float(def.aim_error_for(Difficulty.Level.PILOT)).is_greater(def.aim_error_for(Difficulty.Level.ACE))


func test_validate_rejects_bad_values() -> void:
	var def: GroundUnitDef = _aa()
	def.max_hp = 0
	def.traverse_speed = 0.0
	def.aim_error_deg = PackedFloat32Array([1.0])
	def.collision_radius = 0.0
	var joined: String = " | ".join(def.validate())
	for needle: String in ["max_hp", "traverse_speed", "aim_error_deg", "collision_radius"]:
		assert_str(joined).contains(needle)


func test_bullet_factor_stays_within_its_range() -> void:
	var def: GroundUnitDef = (load(FUEL_TANK) as GroundUnitDef).duplicate()
	for value: float in [0.0, 2.5]:
		def.bullet_factor = value
		assert_str(" | ".join(def.validate())).contains("bullet_factor")


func test_strike_targets_need_bombs_and_convoys_do_not() -> void:
	# M8-57: a T3 fighter shot a radar station in about a second, faster than any bomber could.
	for id: String in ["red_radar", "red_sam_site", "red_fuel_tank", "red_production_hall", "red_cooling_tower"]:
		var hard: GroundUnitDef = load("res://content/units/%s.tres" % id) as GroundUnitDef
		assert_float(hard.bullet_factor).override_failure_message(id).is_less_equal(0.6)
	for id: String in ["red_aa_gun", "red_truck", "red_supply_wagon", "red_patrol_boat"]:
		var soft: GroundUnitDef = load("res://content/units/%s.tres" % id) as GroundUnitDef
		assert_float(soft.bullet_factor).override_failure_message(id).is_equal(1.0)
	# The open-topped carrier (M8-59) is weaker against rounds from above; tanks do not hit it harder for that.
	assert_float((load("res://content/units/red_apc.tres") as GroundUnitDef).bullet_factor).is_greater(1.0)


## M8-75: with the bombs gone a pilot must still be able to stop every vehicle, in about ten
## seconds of hits with the usual twin gun (three passes) and in fifteen with the light gun of a scout.
func test_every_gun_stops_every_vehicle_of_a_ground_battle() -> void:
	var guns: Dictionary[StringName, WeaponDef] = {}
	for file: String in DirAccess.get_files_at("res://content/aircraft"):
		var aircraft: AircraftDef = load("res://content/aircraft/" + file.trim_suffix(".remap")) as AircraftDef
		if aircraft != null and not aircraft.is_drone and aircraft.primary_weapon_id != &"":
			guns[aircraft.primary_weapon_id] = load("res://content/weapons/%s.tres" % aircraft.primary_weapon_id)
	assert_int(guns.size()).is_greater(3)
	for id: String in ["red_heavy_tank", "red_beach_tank", "blue_light_tank", "red_apc", "red_truck", "blue_truck"]:
		var unit: GroundUnitDef = load("res://content/units/%s.tres" % id)
		for gun: WeaponDef in guns.values():
			var health: Health = auto_free(Health.new())
			health.configure(unit.max_hp, unit.armor, Team.Faction.RED, unit.bullet_factor, float(unit.bullet_armor()))
			var info: DamageInfo = DamageInfo.new(gun.damage, DamageInfo.Type.BULLET, Team.Faction.BLUE)
			var seconds: float = unit.max_hp / health.apply_damage(info) / gun.fire_rate
			assert_float(seconds).override_failure_message("%s: %s" % [id, gun.id]).is_less(15.5)
			if gun.id == &"twin_mg":
				assert_float(seconds).override_failure_message(id).is_less(9.0)


## M8-75: a bomb of the smallest bomber that lands within seven metres of a tank destroys it.
func test_one_bomb_destroys_a_tank() -> void:
	var unit: GroundUnitDef = load("res://content/units/red_heavy_tank.tres")
	var bomb: WeaponDef = load("res://content/weapons/bomb_250.tres")
	var health: Health = auto_free(Health.new())
	health.configure(unit.max_hp, unit.armor, Team.Faction.RED, unit.bullet_factor, float(unit.bullet_armor()))
	health.bomb_factor = unit.bomb_factor
	var amount: float = BombPool.falloff_damage(bomb.damage, 7.0, bomb.blast_radius_m)
	var shell: DamageInfo = DamageInfo.new(amount, DamageInfo.Type.EXPLOSIVE, Team.Faction.BLUE)
	assert_float(health.apply_damage(shell)).is_less(unit.max_hp * 0.5)
	shell.is_bomb = true
	health.apply_damage(shell)
	assert_bool(health.is_dead()).is_true()


func test_difficulty_names() -> void:
	assert_str(Difficulty.name_of(Difficulty.Level.ACE)).is_equal("ACE")
	assert_bool(Difficulty.is_valid(3)).is_false()


func test_red_fuel_tank_is_an_unarmed_structure_with_rubble() -> void:
	var def: GroundUnitDef = load(FUEL_TANK)
	assert_array(Array(def.validate())).is_empty()
	assert_int(def.kind).is_equal(GroundUnitDef.Kind.STRUCTURE)
	assert_str(String(def.weapon_id)).is_empty()
	assert_object(def.model).is_not_null()
	assert_object(def.rubble_model).is_not_null()


func test_structure_needs_a_model_and_no_weapon() -> void:
	var def: GroundUnitDef = (load(FUEL_TANK) as GroundUnitDef).duplicate()
	def.model = null
	def.weapon_id = &"flak_gun"
	var joined: String = " | ".join(def.validate())
	assert_str(joined).contains("structure needs a model")
	assert_str(joined).contains("structure must be unarmed")
