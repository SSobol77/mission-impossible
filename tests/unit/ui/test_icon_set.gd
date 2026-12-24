# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Icon set v1 (M3-12, docs/assets/14-ui.md §5): complete, imported, legible at 32 px and ally vs
## enemy distinguishable in greyscale (frame shape, not only colour).
extends GdUnitTestSuite

const UNITS: PackedStringArray = [
	"scout",
	"fighter",
	"bomber",
	"drone_recon",
	"drone_kamikaze",
	"drone_jammer",
	"tank",
	"apc",
	"truck",
	"aa",
	"sam",
	"radar",
	"bridge",
	"depot",
	"factory",
	"airfield",
	"hq",
	"ship",
]
const NEUTRAL: PackedStringArray = [
	"weapon_mg",
	"weapon_missile_ir",
	"weapon_missile_radar",
	"weapon_rocket_pod",
	"weapon_bomb",
	"weapon_glide_bomb",
	"weapon_flares",
	"weapon_decoy",
	"weapon_mark",
	"objective_destroy",
	"objective_recon",
	"objective_protect",
	"objective_escort",
	"objective_reach",
	"objective_survive",
	"objective_capture",
	"icon_settings",
	"icon_pause",
	"icon_back",
	"icon_lock",
	"icon_star_empty",
	"icon_star_full",
	"icon_credits",
	"icon_upgrade_engine",
	"icon_upgrade_armour",
	"icon_upgrade_weapon",
	"icon_lock_warning",
	"icon_wind",
	"icon_night",
	"icon_globe",
	"icon_zoom_in",
	"icon_zoom_out",
	"icon_rotate",
]
const LEGIBLE_PX: int = 32


func test_every_icon_exists_as_texture() -> void:
	for unit: String in UNITS:
		assert_object(IconSet.unit_icon(StringName(unit), true)).is_not_null()
		assert_object(IconSet.unit_icon(StringName(unit), false)).is_not_null()
	for icon: String in NEUTRAL:
		assert_object(IconSet.texture(StringName(icon))).is_not_null()
	assert_int(IconSet.all_icon_names().size()).is_equal(UNITS.size() * 2 + NEUTRAL.size())


func test_objective_kinds_have_icons() -> void:
	for kind: GDScript in [
		DestroyTargetsDef, ReconTargetsDef, ProtectAssetDef, SurviveForDef, ReachAreaDef, EscortUnitDef, HoldPointDef
	]:
		var objective: ObjectiveDef = kind.new()
		assert_object(IconSet.objective_icon(objective)).is_not_null()


## Pixels whose alpha is at least half.
static func _opaque(image: Image) -> Array[bool]:
	var out: Array[bool] = []
	for y: int in image.get_height():
		for x: int in image.get_width():
			out.append(image.get_pixel(x, y).a >= 0.5)
	return out


func test_ally_and_enemy_differ_by_shape_in_greyscale_at_32_px() -> void:
	for unit: String in UNITS:
		var ally: Image = IconSet.greyscale(IconSet.rasterize("ui_blu_unit_" + unit, LEGIBLE_PX))
		var enemy: Image = IconSet.greyscale(IconSet.rasterize("ui_red_unit_" + unit, LEGIBLE_PX))
		var a: Array[bool] = _opaque(ally)
		var e: Array[bool] = _opaque(enemy)
		var differ: int = 0
		for i: int in a.size():
			if a[i] != e[i]:
				differ += 1
		# The rounded square and the diamond differ in at least 15 % of the pixels (corners).
		assert_float(differ / float(a.size())).override_failure_message(unit).is_greater(0.15)
		# Corner probe: ally frames fill the corner area, enemy diamonds leave it empty.
		assert_float(ally.get_pixel(5, 5).a).override_failure_message(unit).is_greater(0.5)
		assert_float(enemy.get_pixel(5, 5).a).override_failure_message(unit).is_less(0.1)


func test_glyphs_keep_enough_light_pixels_at_32_px() -> void:
	var names: PackedStringArray = IconSet.all_icon_names()
	for stem: String in names:
		var image: Image = IconSet.greyscale(IconSet.rasterize(stem, LEGIBLE_PX))
		var light: int = 0
		for y: int in image.get_height():
			for x: int in image.get_width():
				var c: Color = image.get_pixel(x, y)
				if c.a > 0.5 and c.r > 0.75:
					light += 1
		# A glyph that collapses below ~40 light pixels (4 % of 32×32) is not legible.
		assert_int(light).override_failure_message(stem).is_greater(40)
