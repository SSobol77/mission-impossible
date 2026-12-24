# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

const ROCK: String = "res://assets/env/test/props/env_neu_rock_a.glb"


func _scatter(data: PackedFloat32Array) -> PropScatter:
	var s: PropScatter = PropScatter.new()
	s.prop_scene = load(ROCK)
	s.instances = data
	return auto_free(s)


func test_builds_one_multimesh_instance_per_record() -> void:
	var s: PropScatter = _scatter(PackedFloat32Array([10.0, 1.0, -5.0, 90.0, 2.0, 0.0, 0.0, 0.0, 0.0, 1.0]))
	assert_int(s.rebuild()).is_equal(2)
	assert_int(s.multimesh.instance_count).is_equal(2)
	assert_object(s.multimesh.mesh).is_not_null()
	# The headless (dummy) renderer does not keep MultiMesh buffers, so check the computed transform.
	var xf: Transform3D = s.instance_transform(0)
	assert_vector(xf.origin).is_equal(Vector3(10.0, 1.0, -5.0))
	# Yaw 90 deg about +Y maps local +X to -Z; scale 2.
	assert_vector(xf.basis * Vector3.RIGHT).is_equal_approx(Vector3(0.0, 0.0, -2.0), Vector3(1e-4, 1e-4, 1e-4))


func test_mesh_uses_shared_palette_material() -> void:
	var scene: PackedScene = load(ROCK)
	var mesh: Mesh = PropScatter.extract_mesh(scene)
	assert_str(mesh.surface_get_material(0).resource_path).is_equal("res://assets/palette/pal_neu_material.tres")


func test_missing_scene_yields_no_multimesh() -> void:
	var s: PropScatter = PropScatter.new()
	auto_free(s)
	assert_int(s.rebuild()).is_equal(0)
	assert_object(s.multimesh).is_null()
