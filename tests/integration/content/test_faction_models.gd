# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Red faction models and the Blue ground vehicles (M4-07): node contract (aircraft `Propeller` +
## `prop_spin`, ground `Turret` yaw pivot), one shared palette material, triangle budgets.
## Silhouette distinctness is checked by tools/check_silhouettes.py (tests/tools).
extends GdUnitTestSuite

const PALETTE_MATERIAL: String = "res://assets/palette/pal_neu_material.tres"
## LOD1 budget of aircraft (art bible §9); the placeholders are already below it at LOD0.
const AIRCRAFT_LOD1_TRIS: int = 600
const GROUND_TRIS: int = 1500
const AIRCRAFT: Dictionary[String, int] = {
	"res://assets/aircraft/red/fighter_t1/ac_red_fighter_t1.glb": 1,
	"res://assets/aircraft/red/scout_t1/ac_red_scout_t1.glb": 1,
	"res://assets/aircraft/red/bomber_t1/ac_red_bomber_t1.glb": 2,
}
## Ground model -> has a `Turret` yaw pivot.
const GROUND: Dictionary[String, bool] = {
	"res://assets/ground/red/tank/gu_red_tank.glb": true,
	"res://assets/ground/red/apc/gu_red_apc.glb": true,
	"res://assets/ground/blue/tank/gu_blu_tank.glb": true,
	"res://assets/ground/red/truck/gu_red_truck.glb": false,
	"res://assets/ground/blue/truck/gu_blu_truck.glb": false,
	"res://assets/ground/red/sam/gu_red_sam_site.glb": true,
}


func _instance(path: String) -> Node3D:
	var scene: PackedScene = load(path) as PackedScene
	assert_object(scene).is_not_null()
	var model: Node3D = scene.instantiate() as Node3D
	auto_free(model)
	return model


func _triangles_and_materials(root: Node) -> Array:
	var tris: int = 0
	var foreign: PackedStringArray = PackedStringArray()
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var part: MeshInstance3D = node as MeshInstance3D
		var mesh: ArrayMesh = part.mesh as ArrayMesh
		for surface: int in mesh.get_surface_count():
			var indices: int = mesh.surface_get_array_index_len(surface)
			tris += (indices if indices > 0 else mesh.surface_get_array_len(surface)) / 3
			var material: Material = part.get_active_material(surface)
			if material == null or material.resource_path != PALETTE_MATERIAL:
				foreign.append("%s/%d" % [part.name, surface])
	return [tris, foreign]


func test_red_aircraft_follow_the_model_contract() -> void:
	for path: String in AIRCRAFT:
		var model: Node3D = _instance(path)
		var engines: int = AIRCRAFT[path]
		assert_object(model.find_child("Propeller", true, false)).override_failure_message(path).is_not_null()
		if engines > 1:
			assert_object(model.find_child("Propeller2", true, false)).override_failure_message(path).is_not_null()
		var players: Array[Node] = model.find_children("*", "AnimationPlayer", true, false)
		assert_int(players.size()).override_failure_message(path).is_equal(1)
		var player: AnimationPlayer = players[0] as AnimationPlayer
		assert_bool(player.has_animation(&"prop_spin")).override_failure_message(path).is_true()
		# One rotation track per propeller: every engine of the bomber spins.
		assert_int(player.get_animation(&"prop_spin").get_track_count()).is_equal(engines)
		var stats: Array = _triangles_and_materials(model)
		assert_int(stats[0]).override_failure_message(path).is_less_equal(AIRCRAFT_LOD1_TRIS)
		assert_array(stats[1]).override_failure_message(path).is_empty()


func test_ground_models_follow_the_model_contract() -> void:
	for path: String in GROUND:
		var model: Node3D = _instance(path)
		var turret: Node = model.find_child("Turret", true, false)
		assert_bool(turret != null).override_failure_message(path).is_equal(GROUND[path])
		var stats: Array = _triangles_and_materials(model)
		assert_int(stats[0]).override_failure_message(path).is_less_equal(GROUND_TRIS)
		assert_array(stats[1]).override_failure_message(path).is_empty()


func test_lane_units_reference_their_faction_models() -> void:
	var expected: Dictionary[String, String] = {
		"res://content/units/blue_light_tank.tres": "res://assets/ground/blue/tank/gu_blu_tank.glb",
		"res://content/units/blue_truck.tres": "res://assets/ground/blue/truck/gu_blu_truck.glb",
		"res://content/units/red_heavy_tank.tres": "res://assets/ground/red/tank/gu_red_tank.glb",
		"res://content/units/red_apc.tres": "res://assets/ground/red/apc/gu_red_apc.glb",
		"res://content/units/red_truck.tres": "res://assets/ground/red/truck/gu_red_truck.glb",
	}
	for unit: String in expected:
		var def: GroundUnitDef = load(unit) as GroundUnitDef
		assert_object(def.model).override_failure_message(unit).is_not_null()
		assert_str(def.model.resource_path).is_equal(expected[unit])
