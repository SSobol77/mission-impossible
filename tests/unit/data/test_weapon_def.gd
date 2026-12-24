# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

const TWIN_MG: String = "res://content/weapons/twin_mg.tres"
const LIGHT_MG: String = "res://content/weapons/light_mg.tres"


func _twin() -> WeaponDef:
	var def: WeaponDef = load(TWIN_MG)
	return def.duplicate()


func test_content_weapons_load_and_match_balance_sheet() -> void:
	# docs/04-aircraft-units.md §1: Twin MG 8 dmg, 14 rps, 650 m; Light MG 6 dmg, 12 rps, 600 m.
	var twin: WeaponDef = load(TWIN_MG)
	assert_array(Array(twin.validate())).is_empty()
	assert_float(twin.damage).is_equal(8.0)
	assert_float(twin.fire_rate).is_equal(14.0)
	assert_float(twin.range_m).is_equal(650.0)
	var light: WeaponDef = load(LIGHT_MG)
	assert_array(Array(light.validate())).is_empty()
	assert_float(light.damage).is_equal(6.0)
	assert_float(light.fire_rate).is_equal(12.0)
	assert_float(light.range_m).is_equal(600.0)


func test_lifetime_and_interval() -> void:
	var w: WeaponDef = _twin()
	assert_float(w.lifetime()).is_equal_approx(650.0 / 600.0, 1e-6)
	assert_float(w.fire_interval()).is_equal_approx(1.0 / 14.0, 1e-6)


func test_gun_hits_same_band_only() -> void:
	var w: WeaponDef = _twin()
	assert_bool(w.can_hit_band(AltitudeBand.Band.MID, AltitudeBand.Band.MID)).is_true()
	assert_bool(w.can_hit_band(AltitudeBand.Band.MID, AltitudeBand.Band.HIGH)).is_false()
	assert_bool(w.can_hit_band(AltitudeBand.Band.LOW, AltitudeBand.Band.MID)).is_false()


func test_band_mask_and_any_reach() -> void:
	var flak: WeaponDef = _twin()
	flak.band_reach = WeaponDef.ANY_BAND
	flak.target_band_mask = WeaponDef.BAND_MASK_LOW | WeaponDef.BAND_MASK_MID
	assert_bool(flak.can_hit_band(AltitudeBand.Band.LOW, AltitudeBand.Band.MID)).is_true()
	assert_bool(flak.can_hit_band(AltitudeBand.Band.LOW, AltitudeBand.Band.HIGH)).is_false()
	var missile: WeaponDef = _twin()
	missile.band_reach = 1
	assert_bool(missile.can_hit_band(AltitudeBand.Band.LOW, AltitudeBand.Band.MID)).is_true()
	assert_bool(missile.can_hit_band(AltitudeBand.Band.LOW, AltitudeBand.Band.HIGH)).is_false()


func test_validate_rejects_bad_values() -> void:
	var w: WeaponDef = _twin()
	w.damage = 0.0
	w.fire_rate = -1.0
	w.target_band_mask = 0
	w.band_reach = 5
	w.hits_air = false
	w.hits_ground = false
	var joined: String = " | ".join(w.validate())
	for needle: String in ["damage", "fire_rate", "target_band_mask", "band_reach", "air, ground"]:
		assert_str(joined).contains(needle)
