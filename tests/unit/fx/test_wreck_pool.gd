# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

const WRECK: String = "res://assets/aircraft/blue/fighter_t1/ac_blu_fighter_t1_wreck.glb"

var _pool: WreckPool
var _scene: PackedScene


func before_test() -> void:
	Rng.seed_mission(42)
	_scene = load(WRECK) as PackedScene
	_pool = auto_free(WreckPool.new())
	add_child(_pool)


func test_prewarm_creates_parked_copies_with_chunks() -> void:
	_pool.prewarm(_scene, 2)
	assert_int(_pool.free_count(_scene)).is_equal(2)
	assert_int(_pool.get_child_count()).is_equal(2)
	var root: Node3D = _pool.get_child(0) as Node3D
	assert_bool(root.visible).is_false()
	assert_int(root.find_children("Chunk*", "Node3D", true, false).size()).is_between(2, 4)


func test_spawn_throws_chunks_that_fall_and_park_after_lifetime() -> void:
	_pool.prewarm(_scene, 1)
	var pose: Transform3D = Transform3D(Basis.IDENTITY, Vector3(10.0, 120.0, -5.0))
	assert_bool(_pool.spawn(_scene, pose, Vector3(0.0, 0.0, -60.0))).is_true()
	assert_int(_pool.active_count()).is_equal(1)
	assert_int(_pool.free_count(_scene)).is_equal(0)
	# Every copy is in flight: the next death gets no wreck.
	assert_bool(_pool.spawn(_scene, pose, Vector3.ZERO)).is_false()
	var root: Node3D = _pool.get_child(0) as Node3D
	assert_bool(root.visible).is_true()
	var chunk: Node3D = root.find_children("Chunk*", "Node3D", true, false)[0] as Node3D
	var start: Vector3 = chunk.global_position
	for i: int in 60:
		_pool.advance(1.0 / 60.0)
	# One second later: carried forward with the aircraft and falling.
	assert_float(chunk.global_position.z).is_less(start.z - 20.0)
	assert_float(chunk.global_position.y).is_less(start.y + 3.0)
	for i: int in 150:
		_pool.advance(1.0 / 60.0)
	assert_int(_pool.active_count()).is_equal(0)
	assert_int(_pool.free_count(_scene)).is_equal(1)
	assert_bool(root.visible).is_false()


func test_spawn_reuses_parked_copy_from_rest_pose() -> void:
	_pool.prewarm(_scene, 1)
	var root: Node3D = _pool.get_child(0) as Node3D
	var chunk: Node3D = root.find_children("Chunk*", "Node3D", true, false)[0] as Node3D
	var rest: Vector3 = chunk.position
	_pool.spawn(_scene, Transform3D(Basis.IDENTITY, Vector3.ZERO), Vector3.ZERO)
	for i: int in 200:
		_pool.advance(1.0 / 60.0)
	_pool.spawn(_scene, Transform3D(Basis.IDENTITY, Vector3(0.0, 50.0, 0.0)), Vector3.ZERO)
	assert_vector(chunk.position).is_equal_approx(rest, Vector3(0.001, 0.001, 0.001))
	assert_vector(root.position).is_equal(Vector3(0.0, 50.0, 0.0))


func test_null_scene_is_ignored() -> void:
	_pool.prewarm(null)
	assert_bool(_pool.spawn(null, Transform3D.IDENTITY, Vector3.ZERO)).is_false()
