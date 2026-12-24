# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## RenderWarmup (QA F1): everything a fight can show is drawn once at mission start, without
## touching the pools, and the proxies are gone after a few frames.
extends GdUnitTestSuite

const SCENE: String = "res://src/mission/mission_sandbox.tscn"
const DOGFIGHT: String = "res://src/mission/dogfight_sandbox.tscn"


func before_test() -> void:
	SceneRouter.current_params = {}


func _open(path: String) -> FlightSandbox:
	var sandbox: FlightSandbox = (load(path) as PackedScene).instantiate()
	sandbox.use_device_input = false
	add_child(sandbox)
	auto_free(sandbox)
	return sandbox


func _warmup_of(sandbox: FlightSandbox) -> RenderWarmup:
	return sandbox.camera_rig.camera.get_node_or_null(^"RenderWarmup") as RenderWarmup


func _process_materials(root: Node) -> Dictionary[Material, bool]:
	var found: Dictionary[Material, bool] = {}
	for node: Node in root.find_children("*", "GPUParticles3D", true, false):
		found[(node as GPUParticles3D).process_material] = true
	return found


func test_mission_warms_up_every_effect_and_the_damage_material() -> void:
	var sandbox: FlightSandbox = _open(SCENE)
	var warmup: RenderWarmup = _warmup_of(sandbox)
	assert_object(warmup).is_not_null()
	var expected: Dictionary[Material, bool] = _process_materials(sandbox.combat_fx.pool)
	assert_int(expected.size()).is_greater(10)
	assert_array(_process_materials(warmup).keys()).contains(expected.keys())
	var damaged: int = 0
	for node: Node in warmup.find_children("*", "MeshInstance3D", true, false):
		if (node as MeshInstance3D).material_override == AircraftVisual.damaged_material():
			damaged += 1
	assert_int(damaged).is_greater(0)
	assert_int(warmup.find_children("*", "Trail3D", true, false).size()).is_equal(1)
	# The pools did not notice.
	assert_int(sandbox.combat_fx.live_particles()).is_equal(0)
	assert_int(sandbox.combat_fx.pool.shown_instances()).is_equal(0)
	for id: StringName in sandbox.combat_fx.pool.effect_ids():
		assert_int(sandbox.combat_fx.pool.plays(id)).is_equal(0)


func test_proxies_are_tiny_and_disappear() -> void:
	var sandbox: FlightSandbox = _open(DOGFIGHT)
	var warmup: RenderWarmup = _warmup_of(sandbox)
	assert_object(warmup).is_not_null()
	for child: Node in warmup.get_children():
		if not child is Trail3D:
			assert_float((child as Node3D).scale.x).is_equal_approx(RenderWarmup.PROXY_SCALE, 1.0e-6)
		if child is GPUParticles3D:
			# Emitter scale does not shrink particles; full-size billboards were a white flash.
			var quad: QuadMesh = (child as GPUParticles3D).draw_pass_1 as QuadMesh
			var largest: float = ((child as GPUParticles3D).process_material as ParticleProcessMaterial).scale_max
			assert_float(quad.size.x * largest).is_less(0.03)
		if child is MeshInstance3D and (child as MeshInstance3D).mesh is QuadMesh:
			assert_float(((child as MeshInstance3D).mesh as QuadMesh).size.x).is_less(0.03)
	for i: int in RenderWarmup.FRAMES + 3:
		await get_tree().process_frame
	assert_object(_warmup_of(sandbox)).is_null()


func test_equal_sources_share_one_proxy() -> void:
	var root: Node3D = auto_free(Node3D.new())
	var mesh: BoxMesh = BoxMesh.new()
	for i: int in 3:
		var node: MeshInstance3D = MeshInstance3D.new()
		node.mesh = mesh
		root.add_child(node)
	(root.get_child(2) as MeshInstance3D).material_override = StandardMaterial3D.new()
	var camera: Camera3D = auto_free(Camera3D.new())
	add_child(camera)
	var warmup: RenderWarmup = RenderWarmup.start(camera, [root])
	assert_int(warmup.get_child_count()).is_equal(2)
