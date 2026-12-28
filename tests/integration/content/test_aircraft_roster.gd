# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Aircraft roster (M4-08, docs/04-aircraft-units.md §1): 2 factions × 3 roles × 3 tiers per the
## baseline — a higher tier is faster and tougher, Red mirrors Blue within ±16 %, no two aircraft are alike (M8-39), T3
## carries the role's signature weapon. Each T3 ability's behaviour: test_t3_signature_weapons.gd.
extends GdUnitTestSuite

const BIPLANE: String = "res://content/aircraft/blue_biplane_t1.tres"
const GLIDE_BOMB: String = "res://content/weapons/glide_bomb.tres"

const TEAMS: Array[String] = ["blue", "red"]
const ROLES: Array[String] = ["scout", "fighter", "bomber"]
## Fastest top speed of any aircraft, m/s (M8-39; it was 177.5 before).
const TOP_SPEED: float = 135.0


func _def(team: String, role: String, tier: int) -> AircraftDef:
	return load("res://content/aircraft/%s_%s_t%d.tres" % [team, role, tier]) as AircraftDef


func test_eighteen_valid_definitions_with_consistent_identity() -> void:
	var count: int = 0
	for t: int in TEAMS.size():
		for r: int in ROLES.size():
			for tier: int in [1, 2, 3]:
				var def: AircraftDef = _def(TEAMS[t], ROLES[r], tier)
				assert_object(def).is_not_null()
				var label: String = "%s_%s_t%d" % [TEAMS[t], ROLES[r], tier]
				assert_array(def.validate()).override_failure_message(label).is_empty()
				assert_str(String(def.id)).is_equal(label)
				assert_int(def.tier).is_equal(tier)
				assert_int(def.role).is_equal(r)
				assert_int(def.team).is_equal(Team.Faction.BLUE if t == 0 else Team.Faction.RED)
				assert_str(tr(def.name_key)).is_not_equal(String(def.name_key))
				count += 1
	assert_int(count).is_equal(18)


func test_a_higher_tier_is_faster_and_tougher() -> void:
	for team: String in TEAMS:
		for role: String in ROLES:
			for tier: int in [2, 3]:
				var lower: AircraftDef = _def(team, role, tier - 1)
				var def: AircraftDef = _def(team, role, tier)
				var label: String = String(def.id)
				for ratio: float in [
					def.cruise_speed / lower.cruise_speed,
					def.max_speed / lower.max_speed,
					float(def.max_hp) / float(lower.max_hp),
				]:
					assert_float(ratio).override_failure_message(label).is_between(1.04, 1.21)
				assert_float(def.max_turn_rate).is_less_equal(lower.max_turn_rate)


func test_no_two_aircraft_are_alike_and_none_is_too_fast() -> void:
	var seen: Dictionary[String, String] = {}
	for file: String in DirAccess.get_files_at("res://content/aircraft"):
		var def: AircraftDef = load("res://content/aircraft/" + file.trim_suffix(".remap")) as AircraftDef
		var label: String = String(def.id)
		assert_float(def.max_speed).override_failure_message(label).is_less_equal(TOP_SPEED)
		for quality: String in [
			"%d speed %.1f" % [def.team, def.max_speed],
			"%d toughness %d" % [def.team, def.max_hp],
			"%d agility %.1f" % [def.team, def.max_turn_rate],
		]:
			assert_str(seen.get(quality, "")).override_failure_message("%s: %s" % [label, quality]).is_empty()
			seen[quality] = label


## The first loadout is what the hangar shows and flies: it must repeat the weapon stock of the definition.
func test_the_standard_loadout_carries_the_stock_of_the_definition() -> void:
	for file: String in DirAccess.get_files_at("res://content/aircraft"):
		var def: AircraftDef = load("res://content/aircraft/" + file.trim_suffix(".remap")) as AircraftDef
		if def.loadouts.is_empty():
			continue
		var label: String = String(def.id)
		assert_int(def.loadouts[0].secondary_ammo).override_failure_message(label).is_equal(def.secondary_ammo)
		assert_int(def.loadouts[0].special_charges).override_failure_message(label).is_equal(def.special_charges)


## The same aircraft types for both clans (M8-54): as many scouts, fighters and bombers, and the same arms per type.
func test_both_clans_have_the_same_types_with_the_same_arms() -> void:
	# Scouts, fighters, bombers (the order of `AircraftDef.Role`).
	var blue: Array[int] = [0, 0, 0]
	var red: Array[int] = [0, 0, 0]
	for file: String in DirAccess.get_files_at("res://content/aircraft"):
		var def: AircraftDef = load("res://content/aircraft/" + file.trim_suffix(".remap")) as AircraftDef
		if def.team != Team.Faction.BLUE:
			red[def.role] += 1
			continue
		blue[def.role] += 1
		var twin: AircraftDef = load("res://content/aircraft/" + String(def.id).replace("blue_", "red_") + ".tres")
		var label: String = String(def.id)
		assert_object(twin).override_failure_message(label).is_not_null()
		assert_int(twin.role).override_failure_message(label).is_equal(def.role)
		assert_str(_arms(twin)).override_failure_message(label).is_equal(_arms(def))
	assert_array(blue).is_equal([4, 6, 5] as Array[int])
	assert_array(red).is_equal(blue)


func _arms(def: AircraftDef) -> String:
	var turrets: PackedStringArray = PackedStringArray()
	for turret: TurretDef in def.turrets:
		turrets.append(String(turret.id))
	return (
		"%s %s x%d %s x%d %s"
		% [
			def.primary_weapon_id,
			def.secondary_weapon_id,
			def.secondary_ammo,
			def.special_ability_id,
			def.special_charges,
			",".join(turrets)
		]
	)


func test_the_condor_is_the_toughest_aircraft_and_the_only_one_without_a_blind_side() -> void:
	for file: String in DirAccess.get_files_at("res://content/aircraft"):
		var def: AircraftDef = load("res://content/aircraft/" + file.trim_suffix(".remap")) as AircraftDef
		var all_round: bool = def.turrets.any(func(turret: TurretDef) -> bool: return turret.arc_deg >= 360.0)
		var condor: bool = String(def.id).contains("condor")
		assert_bool(all_round).override_failure_message(String(def.id)).is_equal(condor)
		assert_bool(def.max_hp >= 460 and def.armor >= 7).override_failure_message(String(def.id)).is_equal(condor)


func test_red_mirrors_blue_within_fifteen_percent() -> void:
	for role: String in ROLES:
		for tier: int in [1, 2, 3]:
			var blue: AircraftDef = _def("blue", role, tier)
			var red: AircraftDef = _def("red", role, tier)
			var ratios: Array[float] = [
				red.cruise_speed / blue.cruise_speed,
				red.max_speed / blue.max_speed,
				float(red.max_hp) / float(blue.max_hp),
				red.max_turn_rate / blue.max_turn_rate,
			]
			for ratio: float in ratios:
				assert_float(ratio).override_failure_message(String(red.id)).is_between(0.84, 1.16)


func test_t3_signature_weapons_and_t2_upgrades() -> void:
	var radar: WeaponDef = load("res://content/weapons/radar_missile.tres")
	var ir: WeaponDef = load("res://content/weapons/ir_missile.tres")
	var glide: WeaponDef = load(GLIDE_BOMB)
	assert_int(radar.band_reach).is_equal(WeaponDef.ANY_BAND)
	assert_float(radar.lock_time).is_greater(ir.lock_time)
	assert_bool(glide.guided).is_true()
	for team: String in TEAMS:
		assert_object(_def(team, "scout", 3).decoy).is_not_null()
		assert_object(_def(team, "scout", 2).decoy).is_null()
		assert_str(String(_def(team, "scout", 2).primary_weapon_id)).is_equal("twin_mg")
		assert_str(String(_def(team, "fighter", 3).secondary_weapon_id)).is_equal("radar_missile")
		assert_int(_def(team, "fighter", 2).secondary_ammo).is_greater(_def("blue", "fighter", 1).secondary_ammo)
		assert_str(String(_def(team, "bomber", 3).secondary_weapon_id)).is_equal("glide_bomb")
		assert_int(_def(team, "bomber", 2).secondary_ammo).is_greater(_def("blue", "bomber", 1).secondary_ammo)


func test_signature_definitions_validate_their_rules() -> void:
	var decoy: DecoyDef = (load("res://content/abilities/decoy_scout.tres") as DecoyDef).duplicate()
	assert_array(decoy.validate()).is_empty()
	decoy.lifetime_s = 0.0
	assert_str(", ".join(decoy.validate())).contains("lifetime_s")
	var scout: AircraftDef = _def("blue", "scout", 3).duplicate()
	scout.secondary_weapon_id = &"ir_missile"
	assert_str(", ".join(scout.validate())).contains("decoy needs the secondary input")
	var glide: WeaponDef = (load(GLIDE_BOMB) as WeaponDef).duplicate()
	glide.steer_accel = 0.0
	assert_str(", ".join(glide.validate())).contains("guided bomb needs")
	var gun: WeaponDef = (load("res://content/weapons/twin_mg.tres") as WeaponDef).duplicate()
	gun.guided = true
	assert_str(", ".join(gun.validate())).contains("only bombs can be guided")


## Second tier-1 fighter from the owner's model (M8-29): a choice in the hangar, not a stronger aircraft.
func test_biplane_is_a_lighter_and_more_agile_choice() -> void:
	var biplane: AircraftDef = load(BIPLANE)
	var fighter: AircraftDef = _def("blue", "fighter", 1)
	assert_array(biplane.validate()).is_empty()
	assert_int(biplane.role).is_equal(fighter.role)
	assert_int(biplane.tier).is_equal(1)
	assert_float(biplane.max_turn_rate).is_greater(fighter.max_turn_rate)
	assert_float(biplane.loop_radius).is_less(fighter.loop_radius)
	assert_float(biplane.max_speed).is_less(fighter.max_speed)
	assert_int(biplane.max_hp).is_less(fighter.max_hp)
	assert_int(biplane.secondary_ammo).is_less(fighter.secondary_ammo)
	assert_str(tr(biplane.name_key)).is_not_equal(String(biplane.name_key))


func test_biplane_is_recommended_wherever_the_t1_fighter_is_after_the_tutorial() -> void:
	var offered: int = 0
	for i: int in range(1, 25):
		var mission: MissionDef = load("res://content/missions/m%02d/mission.tres" % i)
		var has_biplane: bool = AircraftUnlocks.has_id(mission.allowed_aircraft, &"blue_biplane_t1")
		assert_bool(has_biplane).override_failure_message(String(mission.id)).is_equal(
			AircraftUnlocks.has_id(mission.allowed_aircraft, &"blue_fighter_t1")
		)
		offered += 1 if has_biplane else 0
	assert_int(offered).is_equal(9)


func test_biplane_shares_the_upgrades_of_the_fighter() -> void:
	var economy: EconomyDef = load("res://content/campaign/economy.tres")
	var state: CampaignState = CampaignState.new()
	state.upgrades["blue_fighter_t1/engine"] = 2
	var biplane: AircraftDef = load(BIPLANE)
	assert_str(String(biplane.upgrade_id())).is_equal("blue_fighter_t1")
	assert_float(economy.modified(biplane, state).max_speed).is_equal_approx(
		biplane.max_speed * (1.0 + economy.speed_gain * 2.0), 0.001
	)


## Four more tier-1 aircraft (M8-31): each is better in one thing and worse in another than the aircraft of its family.
func test_new_tier_one_aircraft_trade_one_quality_for_another() -> void:
	var family: Dictionary[String, String] = {
		"falcon": "fighter", "goshawk": "fighter", "stork": "scout", "condor": "bomber", "kestrel": "bomber"
	}
	for aircraft_name: String in family:
		var def: AircraftDef = load("res://content/aircraft/blue_%s_t1.tres" % aircraft_name)
		var base: AircraftDef = _def("blue", family[aircraft_name], 1)
		assert_array(def.validate()).override_failure_message(aircraft_name).is_empty()
		assert_int(def.role).is_equal(base.role)
		assert_int(def.tier).is_equal(1)
		assert_str(String(def.upgrade_id())).is_equal(String(base.id))
		assert_bool(AircraftUnlocks.has_id(AircraftUnlocks.roster().aircraft, def.id)).is_true()
		assert_str(tr(def.name_key)).is_not_equal(String(def.name_key))
		var faster: bool = def.max_speed > base.max_speed
		assert_bool(faster or def.max_turn_rate > base.max_turn_rate or def.max_hp > base.max_hp).is_true()
		var weaker: bool = def.max_hp < base.max_hp
		assert_bool(weaker or def.max_speed < base.max_speed or def.max_turn_rate < base.max_turn_rate).is_true()
	var condor: AircraftDef = load("res://content/aircraft/blue_condor_t1.tres")
	var pelican: AircraftDef = _def("blue", "bomber", 1)
	assert_int(condor.secondary_ammo).is_greater(pelican.secondary_ammo)
	assert_float(condor.max_speed).is_less(pelican.max_speed)
	assert_str(String(condor.gun_loadout_id())).is_equal("condor_t1_gunship")
