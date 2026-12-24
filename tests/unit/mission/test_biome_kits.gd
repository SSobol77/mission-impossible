# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## M7-01: the Act II-IV biome kit scenes (tools/gen_biome_kits.py) and the terrain material hook.
extends GdUnitTestSuite

const BIOMES: Array[String] = ["iron_valley", "ash_coast", "red_citadel"]
const GROUND_SHADER: String = "res://assets/env/shared/terrain/env_neu_biome_ground.gdshader"
const PALETTE_MATERIAL: String = "res://assets/palette/pal_neu_material.tres"
const ROCK: String = "res://assets/env/test/props/env_neu_rock_a.glb"


func _kit(biome: String) -> Node3D:
	var scene: PackedScene = load("res://assets/env/%s/env_neu_%s_kit.tscn" % [biome, biome])
	var root: Node3D = scene.instantiate() as Node3D
	add_child(root)
	return auto_free(root)


func _meshes(node: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for found: Node in node.find_children("*", "MeshInstance3D", true, false):
		out.append(found as MeshInstance3D)
	return out


func test_each_kit_scatters_at_least_15_props() -> void:
	for biome: String in BIOMES:
		var root: Node3D = _kit(biome)
		var kinds: int = 0
		for child: Node in root.get_node("Props").get_children():
			var scatter := child as PropScatter
			assert_object(scatter).is_not_null()
			assert_object(scatter.multimesh).override_failure_message("%s/%s" % [biome, child.name]).is_not_null()
			(
				assert_int(scatter.multimesh.instance_count)
				. override_failure_message("%s/%s" % [biome, child.name])
				. is_greater(0)
			)
			kinds += 1
		assert_int(kinds).override_failure_message(biome).is_greater_equal(15)
		assert_int(root.get_node("Landmarks").get_child_count()).override_failure_message(biome).is_greater_equal(1)
		assert_str(str(root.get_meta("biome"))).is_equal(biome)


func test_terrain_tile_uses_the_biome_ground_material() -> void:
	for biome: String in BIOMES:
		var root: Node3D = _kit(biome)
		var meshes: Array[MeshInstance3D] = _meshes(root.get_node("Terrain"))
		assert_int(meshes.size()).is_greater(0)
		for mesh: MeshInstance3D in meshes:
			var material := mesh.material_override as ShaderMaterial
			assert_object(material).override_failure_message(biome).is_not_null()
			assert_str(material.resource_path).is_equal(
				"res://assets/env/%s/terrain/env_neu_%s_ground.tres" % [biome, biome]
			)
			assert_str(material.shader.resource_path).is_equal(GROUND_SHADER)
			assert_int(mesh.cast_shadow).is_equal(GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)


func test_kit_props_keep_the_palette_material() -> void:
	for biome: String in BIOMES:
		var root: Node3D = _kit(biome)
		for child: Node in root.get_node("Props").get_children():
			var mesh: Mesh = (child as PropScatter).multimesh.mesh
			assert_str(mesh.surface_get_material(0).resource_path).is_equal(PALETTE_MATERIAL)


func test_ground_material_skips_water_and_roads() -> void:
	var terrain: Node3D = auto_free(Node3D.new())
	terrain.set_script(load("res://src/mission/river_light.gd"))
	var material: ShaderMaterial = ShaderMaterial.new()
	terrain.set("ground_material", material)
	for section_name: String in ["TerrainTile", "Water", "Roads"]:
		var section: Node3D = (load(ROCK) as PackedScene).instantiate() as Node3D
		section.name = section_name
		terrain.add_child(section)
	add_child(terrain)
	for mesh: MeshInstance3D in _meshes(terrain.get_node("TerrainTile")):
		assert_object(mesh.material_override).is_same(material)
	for section_name: String in ["Water", "Roads"]:
		for mesh: MeshInstance3D in _meshes(terrain.get_node(section_name)):
			assert_object(mesh.material_override).is_null()
			assert_int(mesh.cast_shadow).is_equal(GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
