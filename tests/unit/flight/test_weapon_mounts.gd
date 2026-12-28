# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Arms on the airframe (M4-12, M8-53): the model shows exactly the arms that the definition fires, one draw call for
## all stores, stores disappear as ammo is spent, and every weapon with a store model resolves it per team.
extends GdUnitTestSuite

const IR: String = "res://content/weapons/ir_missile.tres"
const BOMB: String = "res://content/weapons/bomb_250.tres"
const GLIDE: String = "res://content/weapons/glide_bomb.tres"
const RADAR: String = "res://content/weapons/radar_missile.tres"
const SAM: String = "res://content/weapons/sam_missile.tres"
const AIRCRAFT_DIR: String = "res://content/aircraft/"


func _aircraft() -> Array[AircraftDef]:
	var out: Array[AircraftDef] = []
	for file: String in DirAccess.get_files_at(AIRCRAFT_DIR):
		out.append(load(AIRCRAFT_DIR + file.trim_suffix(".remap")) as AircraftDef)
	return out


func _built(def: AircraftDef, draw_distance: float = 0.0) -> WeaponMounts:
	var model: Node3D = auto_free(def.model_scene.instantiate())
	var mounts: WeaponMounts = WeaponMounts.new()
	mounts.build(model, def, def.arms, draw_distance)
	return mounts


## Every loadout of every aircraft shows what it flies: a missile per round on its own pylon, bombs inside the
## bay (the Kestrel, a light dive bomber, has racks under the lower wing: M8-68),
## a barrel per barrel of the gun and a turret per turret.
func test_the_model_carries_exactly_the_arms_of_the_definition() -> void:
	for base: AircraftDef in _aircraft():
		var variants: Array[AircraftDef] = [base]
		for loadout: LoadoutDef in base.loadouts:
			variants.append(base.with_loadout(loadout.id))
		for def: AircraftDef in variants:
			var label: String = "%s, %d stores, %s" % [def.id, def.secondary_ammo, def.primary_weapon_id]
			var mounts: WeaponMounts = _built(def)
			var outside: int = 0 if def.arms.internal_bay else def.secondary_ammo
			assert_int(mounts.visible_count()).override_failure_message(label).is_equal(outside)
			var gun: WeaponDef = WeaponMounts.weapon(def.primary_weapon_id)
			assert_int(mounts.barrel_count()).override_failure_message(label).is_equal(gun.barrels)
			assert_int(mounts.turrets.size()).override_failure_message(label).is_equal(def.turrets.size())
			assert_bool(def.arms.internal_bay).override_failure_message(label).is_equal(
				def.role == AircraftDef.Role.BOMBER and not String(def.id).contains("kestrel")
			)


func test_layouts_are_symmetric_and_lie_on_the_airframe() -> void:
	for def: AircraftDef in _aircraft():
		var label: String = String(def.id)
		var model: Node3D = auto_free(def.model_scene.instantiate())
		var bounds: AABB = WeaponMounts.model_bounds(model).grow(0.35)
		assert_array(def.arms.validate()).override_failure_message(label).is_empty()
		var points: Array[Vector3] = def.arms.store_points(def.arms.capacity())
		assert_int(points.size()).override_failure_message(label).is_equal(def.arms.capacity())
		for i: int in range(0, points.size() - 1, 2):
			assert_float(points[i].x).override_failure_message(label).is_equal_approx(-points[i + 1].x, 0.001)
		points.append_array(Array(def.arms.turret_points))
		for point: Vector3 in points:
			assert_bool(bounds.has_point(point)).override_failure_message("%s %s" % [label, point]).is_true()


func test_an_odd_store_hangs_on_the_centre_line() -> void:
	var goshawk: AircraftDef = load(AIRCRAFT_DIR + "blue_goshawk_t1.tres")
	var points: Array[Vector3] = goshawk.arms.store_points(3)
	assert_int(points.size()).is_equal(3)
	assert_float(points[2].x).is_equal_approx(0.0, 0.001)
	assert_int(goshawk.arms.store_points(2).size()).is_equal(2)


func test_build_draws_all_stores_with_one_multimesh_and_hides_spent_ones() -> void:
	var def: AircraftDef = load(AIRCRAFT_DIR + "blue_fighter_t1.tres")
	var model: Node3D = auto_free(def.model_scene.instantiate())
	var mounts: WeaponMounts = WeaponMounts.new()
	mounts.build(model, def, def.arms, 300.0)
	assert_int(model.find_children("*", "MultiMeshInstance3D", true, false).size()).is_equal(1)
	assert_int(mounts.slots).is_equal(4)
	assert_float(mounts.instance.visibility_range_end).is_equal(300.0)
	assert_int(mounts.instance.cast_shadow).is_equal(GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	mounts.set_remaining(3)
	assert_int(mounts.visible_count()).is_equal(3)
	mounts.set_remaining(0)
	assert_int(mounts.visible_count()).is_equal(0)
	assert_bool(mounts.instance.visible).is_false()
	# Rebuilding replaces the old arms instead of stacking a second set.
	mounts.build(model, def.with_loadout(&"fighter_t1_flares"), def.arms)
	var sets: Array[Node] = model.get_children().filter(
		func(node: Node) -> bool: return node.name == WeaponMounts.ARMS_NAME
	)
	assert_int(sets.size()).is_equal(1)
	assert_int(mounts.visible_count()).is_equal(2)


func test_no_arms_without_a_layout_and_no_stores_without_ammo() -> void:
	var def: AircraftDef = (load(AIRCRAFT_DIR + "blue_fighter_t1.tres") as AircraftDef).duplicate()
	var model: Node3D = auto_free(Node3D.new())
	var mounts: WeaponMounts = WeaponMounts.new()
	mounts.build(model, def, null)
	assert_int(model.get_child_count()).is_equal(0)
	assert_int(mounts.visible_count()).is_equal(0)
	def.secondary_ammo = 0
	mounts.build(model, def, def.arms)
	assert_int(mounts.visible_count()).is_equal(0)
	assert_int(mounts.barrel_count()).is_equal(2)


func test_the_barrels_fire_in_turn() -> void:
	var def: AircraftDef = load(AIRCRAFT_DIR + "blue_falcon_t1.tres")
	var mounts: WeaponMounts = _built(def)
	var seen: Dictionary[Vector3, bool] = {}
	for shot: int in 6:
		seen[mounts.muzzle_of(shot)] = true
	assert_int(seen.size()).is_equal(6)
	assert_vector(mounts.muzzle_of(6)).is_equal(mounts.muzzle_of(0))


func test_bay_doors_open_for_a_bomb_and_close_again() -> void:
	var mounts: WeaponMounts = _built(load(AIRCRAFT_DIR + "blue_condor_t1.tres") as AircraftDef)
	assert_object(mounts.instance).is_null()
	assert_bool(mounts.bay_is_open()).is_false()
	mounts.open_bay()
	mounts.update(0.5)
	assert_bool(mounts.bay_is_open()).is_true()
	mounts.update(WeaponMounts.BAY_OPEN_S)
	assert_bool(mounts.bay_is_open()).is_false()


func test_a_turret_turns_to_its_target_and_back() -> void:
	var mounts: WeaponMounts = _built(load(AIRCRAFT_DIR + "blue_bomber_t1.tres") as AircraftDef)
	var rest: float = mounts.turrets[0].rotation.y
	mounts.aim_turret(0, rest + 0.5, 10.0)
	assert_float(angle_difference(mounts.turrets[0].rotation.y, rest + 0.5)).is_equal_approx(0.0, 0.001)
	mounts.aim_turret(0, INF, 10.0)
	assert_float(angle_difference(mounts.turrets[0].rotation.y, rest)).is_equal_approx(0.0, 0.001)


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
