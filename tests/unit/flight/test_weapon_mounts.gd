# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Weapon stores (M4-12): symmetric hardpoint layout, one draw call for all stores, stores
## disappear as ammo is spent, and every weapon with a store model resolves it per team.
extends GdUnitTestSuite

const IR: String = "res://content/weapons/ir_missile.tres"
const BOMB: String = "res://content/weapons/bomb_250.tres"
const GLIDE: String = "res://content/weapons/glide_bomb.tres"
const RADAR: String = "res://content/weapons/radar_missile.tres"
const SAM: String = "res://content/weapons/sam_missile.tres"
const FIGHTER_MODEL: String = "res://assets/aircraft/blue/fighter_t1/ac_blu_fighter_t1.glb"
const BOUNDS: AABB = AABB(Vector3(-5.0, -1.0, -6.0), Vector3(10.0, 2.0, 12.0))


func test_positions_are_mirrored_pairs_inner_first() -> void:
	var spots: Array[Vector3] = WeaponMounts.positions(BOUNDS, WeaponDef.Kind.MISSILE, 4, PackedVector3Array())
	assert_int(spots.size()).is_equal(4)
	assert_float(spots[0].x).is_equal_approx(5.0 * WeaponMounts.MISSILE_SPAN_FRACTIONS[0], 0.001)
	assert_float(spots[1].x).is_equal_approx(-spots[0].x, 0.001)
	assert_float(spots[2].x).is_equal_approx(5.0 * WeaponMounts.MISSILE_SPAN_FRACTIONS[1], 0.001)
	assert_float(spots[3].x).is_equal_approx(-spots[2].x, 0.001)
	# Pylons hang below the wing root, at the centre of the model's length.
	for spot: Vector3 in spots:
		assert_float(spot.y).is_equal_approx(-1.0 + 2.0 * WeaponMounts.PYLON_HEIGHT_FRACTION, 0.001)
		assert_float(spot.z).is_equal_approx(0.0, 0.001)


func test_bombs_hang_closer_to_the_fuselage_than_missiles() -> void:
	var bombs: Array[Vector3] = WeaponMounts.positions(BOUNDS, WeaponDef.Kind.BOMB, 4, PackedVector3Array())
	var missiles: Array[Vector3] = WeaponMounts.positions(BOUNDS, WeaponDef.Kind.MISSILE, 4, PackedVector3Array())
	assert_float(absf(bombs[3].x)).is_less(absf(missiles[0].x))


func test_odd_count_puts_the_last_store_on_the_centre_line() -> void:
	var spots: Array[Vector3] = WeaponMounts.positions(BOUNDS, WeaponDef.Kind.BOMB, 3, PackedVector3Array())
	assert_int(spots.size()).is_equal(3)
	assert_float(spots[2].x).is_equal(0.0)
	var one: Array[Vector3] = WeaponMounts.positions(BOUNDS, WeaponDef.Kind.BOMB, 1, PackedVector3Array())
	assert_int(one.size()).is_equal(1)
	assert_float(one[0].x).is_equal(0.0)


func test_explicit_hardpoints_win_and_are_mirrored() -> void:
	var points: PackedVector3Array = PackedVector3Array([Vector3(-1.5, -0.4, 0.3), Vector3(2.5, -0.2, 0.1)])
	var spots: Array[Vector3] = WeaponMounts.positions(BOUNDS, WeaponDef.Kind.MISSILE, 4, points)
	assert_vector(spots[0]).is_equal(Vector3(1.5, -0.4, 0.3))
	assert_vector(spots[1]).is_equal(Vector3(-1.5, -0.4, 0.3))
	assert_vector(spots[2]).is_equal(Vector3(2.5, -0.2, 0.1))
	assert_vector(spots[3]).is_equal(Vector3(-2.5, -0.2, 0.1))
	# More stores than hardpoints: the count is capped by the available pairs (+ centre line).
	assert_int(WeaponMounts.positions(BOUNDS, WeaponDef.Kind.MISSILE, 8, points).size()).is_equal(5)


func test_build_draws_all_stores_with_one_multimesh_and_hides_spent_ones() -> void:
	var model: Node3D = (load(FIGHTER_MODEL) as PackedScene).instantiate() as Node3D
	auto_free(model)
	var mounts: WeaponMounts = WeaponMounts.new()
	mounts.build(model, load(IR) as WeaponDef, 4, Team.Faction.BLUE, PackedVector3Array(), 300.0)
	var nodes: Array[Node] = model.find_children(String(WeaponMounts.NODE_NAME), "MultiMeshInstance3D", false, false)
	assert_int(nodes.size()).is_equal(1)
	assert_int(mounts.slots).is_equal(4)
	assert_int(mounts.visible_count()).is_equal(4)
	assert_float(mounts.instance.visibility_range_end).is_equal(300.0)
	assert_int(mounts.instance.cast_shadow).is_equal(GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	mounts.set_remaining(3)
	assert_int(mounts.visible_count()).is_equal(3)
	mounts.set_remaining(0)
	assert_int(mounts.visible_count()).is_equal(0)
	assert_bool(mounts.instance.visible).is_false()
	# Rebuilding replaces the old node instead of stacking a second one.
	mounts.build(model, load(BOMB) as WeaponDef, 12, Team.Faction.BLUE, PackedVector3Array())
	(
		assert_int(model.get_children().filter(func(n: Node) -> bool: return n.name == WeaponMounts.NODE_NAME).size())
		. is_equal(1)
	)
	assert_int(mounts.slots).is_equal((load(BOMB) as WeaponDef).max_visible_stores)


func test_no_stores_without_weapon_or_ammo() -> void:
	var model: Node3D = Node3D.new()
	auto_free(model)
	var mounts: WeaponMounts = WeaponMounts.new()
	mounts.build(model, null, 4, Team.Faction.BLUE, PackedVector3Array())
	assert_int(mounts.visible_count()).is_equal(0)
	mounts.build(model, load(IR) as WeaponDef, 0, Team.Faction.BLUE, PackedVector3Array())
	assert_int(mounts.visible_count()).is_equal(0)
	assert_int(model.get_child_count()).is_equal(0)


func test_every_store_weapon_has_a_model_per_team() -> void:
	for path: String in [IR, BOMB, GLIDE, RADAR, SAM]:
		var weapon: WeaponDef = load(path) as WeaponDef
		for team: Team.Faction in [Team.Faction.BLUE, Team.Faction.RED]:
			var scene: PackedScene = weapon.store_model(team)
			assert_object(scene).override_failure_message("%s has no store model" % path).is_not_null()
			assert_object(WeaponModels.mesh_of(scene)).is_not_null()
	# Red missiles have their own colours; neutral bombs share one model.
	var ir: WeaponDef = load(IR) as WeaponDef
	assert_str(ir.store_model(Team.Faction.RED).resource_path).contains("/red/")
	var bomb: WeaponDef = load(BOMB) as WeaponDef
	assert_str(bomb.store_model(Team.Faction.RED).resource_path).is_equal(
		bomb.store_model(Team.Faction.BLUE).resource_path
	)
