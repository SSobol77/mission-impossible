# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

var _pool: FxPool


func before_test() -> void:
	_pool = auto_free(FxPool.new())
	add_child(_pool)
	_pool.set_process(false)


func test_catalog_covers_doc_ids_and_every_effect_plays() -> void:
	var docs: PackedStringArray = PackedStringArray()
	for effect: FxEffect in FxCatalog.all():
		docs.append(effect.doc_id)
		assert_float(effect.duration()).override_failure_message(effect.doc_id).is_greater(0.0)
		# docs/assets/12 §0: lifetime <= 3 s per particle layer; chained layers may end later.
		for layer: FxLayer in effect.layers:
			assert_float(layer.lifetime).override_failure_message(effect.doc_id).is_less_equal(3.0)
		assert_float(effect.duration()).is_less_equal(4.0)
	for doc_id: String in [
		"FX-MUZZLE-CANNON",
		"FX-SHELL-EJECT",
		"FX-MSL-LAUNCH",
		"FX-FLARE",
		"FX-HIT-METAL",
		"FX-HIT-GROUND",
		"FX-HIT-WATER",
		"FX-EXP-AIR-S",
		"FX-EXP-AIR-M",
		"FX-EXP-AIR-L",
		"FX-FLAK-BURST",
		"FX-EXP-GND-S",
		"FX-EXP-GND-M",
		"FX-EXP-GND-L",
		"FX-EXP-WATER",
		"FX-CRASH"
	]:
		assert_bool(docs.has(doc_id)).override_failure_message(doc_id).is_true()
	_pool.set_quality(FxTier.Tier.HIGH, false)
	for id: StringName in _pool.effect_ids():
		_pool.advance(5.0)
		assert_bool(_pool.play_at(id, Vector3(0, 10, 0))).override_failure_message(String(id)).is_true()
		assert_int(_pool.plays(id)).is_equal(1)


func test_tiers_scale_particle_counts() -> void:
	var effect: FxEffect = FxCatalog.exp_air_m()
	var medium: int = effect.particle_count(FxTier.Tier.MEDIUM)
	assert_int(medium).is_equal(1 + 32 + 16 + 4 + 14)
	assert_int(effect.particle_count(FxTier.Tier.LOW)).is_equal(1 + 13 + 6 + 2 + 6)
	assert_int(effect.particle_count(FxTier.Tier.HIGH)).is_equal(2 + 48 + 24 + 6 + 21)
	# Shell casings exist on HIGH only.
	assert_int(FxCatalog.shell_eject().particle_count(FxTier.Tier.MEDIUM)).is_equal(0)
	assert_int(FxCatalog.shell_eject().particle_count(FxTier.Tier.HIGH)).is_greater(0)
	_pool.set_quality(FxTier.Tier.LOW, false)
	var low_total: int = 0
	for emitter: GPUParticles3D in _first_emitters(FxCatalog.EXP_AIR_M):
		low_total += emitter.amount
	assert_int(low_total).is_equal(effect.particle_count(FxTier.Tier.LOW))


func test_reduce_flashes_removes_flash_layers_and_lights() -> void:
	_pool.set_quality(FxTier.Tier.HIGH, false)
	var with_flash: int = _first_emitters(FxCatalog.EXP_AIR_M).size()
	assert_int(_lights_under(FxCatalog.EXP_AIR_M)).is_equal(1)
	_pool.set_quality(FxTier.Tier.HIGH, true)
	assert_int(_first_emitters(FxCatalog.EXP_AIR_M).size()).is_equal(with_flash - 1)
	assert_int(_lights_under(FxCatalog.EXP_AIR_M)).is_equal(0)
	_pool.set_quality(FxTier.Tier.MEDIUM, false)
	assert_int(_lights_under(FxCatalog.EXP_AIR_M)).is_equal(0)


func test_high_tier_light_flash_fades_out() -> void:
	_pool.set_quality(FxTier.Tier.HIGH, false)
	_pool.play_at(FxCatalog.EXP_AIR_S, Vector3.ZERO)
	var light: OmniLight3D = _light_of(FxCatalog.EXP_AIR_S)
	assert_bool(light.visible).is_true()
	_pool.advance(0.1)
	assert_float(light.light_energy).is_less(3.0)
	_pool.advance(0.2)
	assert_bool(light.visible).is_false()


func test_chained_layers_start_after_their_delay() -> void:
	_pool.play_at(FxCatalog.EXP_GND_L, Vector3.ZERO)
	var emitters: Array[GPUParticles3D] = _pool.last_emitters(FxCatalog.EXP_GND_L)
	var effect: FxEffect = _pool.effect(FxCatalog.EXP_GND_L)
	var started_now: int = 0
	for emitter: GPUParticles3D in emitters:
		if emitter.emitting:
			started_now += 1
	var immediate: int = 0
	for layer: FxLayer in effect.layers:
		if layer.delay <= 0.0 and effect.layer_enabled(layer, _pool.tier, _pool.reduce_flashes):
			immediate += 1
	assert_int(started_now).is_equal(immediate)
	_pool.advance(1.3)
	var started_later: int = 0
	for emitter: GPUParticles3D in emitters:
		if emitter.emitting:
			started_later += 1
	assert_int(started_later).is_greater(started_now)


func test_ground_marks_pool_recycles_oldest() -> void:
	for i: int in FxPool.GROUND_MARKS + 5:
		_pool.advance(4.0)
		_pool.play_at(FxCatalog.EXP_GND_S, Vector3(i * 10, 0, 0))
	assert_int(_pool.marks_used).is_equal(FxPool.GROUND_MARKS + 5)
	assert_int(_pool.visible_marks()).is_equal(FxPool.GROUND_MARKS)
	# One MultiMesh per mark kind (M6-06): a single kind on screen is one draw call.
	assert_int(_pool.visible_mark_layers()).is_equal(1)


func test_ground_marks_of_three_kinds_use_three_layers_and_recycle_across_kinds() -> void:
	for i: int in FxPool.GROUND_MARKS:
		_pool.place_mark(FxEffect.Mark.SCORCH, Vector3(i, 0, 0), 4.0)
	_pool.place_mark(FxEffect.Mark.CRATER, Vector3.ZERO, 4.0)
	_pool.place_mark(FxEffect.Mark.FOAM, Vector3.ZERO, 4.0)
	assert_int(_pool.visible_marks()).is_equal(FxPool.GROUND_MARKS)
	assert_int(_pool.visible_mark_layers()).is_equal(3)
	# Recycle every scorch slot with craters: the scorch layer is hidden again.
	for i: int in FxPool.GROUND_MARKS - 2:
		_pool.place_mark(FxEffect.Mark.CRATER, Vector3(i, 0, 0), 4.0)
	assert_int(_pool.visible_mark_layers()).is_equal(2)
	assert_int(_pool.visible_marks()).is_equal(FxPool.GROUND_MARKS)


func test_instances_are_hidden_when_their_effect_is_over() -> void:
	var effect_def: FxEffect = _pool.effect(FxCatalog.EXP_AIR_M)
	assert_int(_pool.shown_instances()).is_equal(0)
	assert_bool(_pool.play_at(FxCatalog.EXP_AIR_M, Vector3.ZERO)).is_true()
	var root: Node3D = _pool.last_emitters(FxCatalog.EXP_AIR_M)[0].get_parent() as Node3D
	assert_bool(root.visible).is_true()
	assert_int(_pool.shown_instances()).is_equal(1)
	_pool.advance(effect_def.duration())
	assert_bool(root.visible).is_true()
	_pool.advance(effect_def.duration() * FxPool.HIDE_AFTER)
	assert_bool(root.visible).is_false()
	assert_int(_pool.shown_instances()).is_equal(0)


func test_emitter_cap_limits_concurrent_bursts() -> void:
	_pool.set_emitter_cap(8)
	var played: int = 0
	for i: int in 10:
		if _pool.play_at(FxCatalog.EXP_AIR_M, Vector3(i * 50, 0, 0)):
			played += 1
	var per_play: int = _pool.last_emitters(FxCatalog.EXP_AIR_M).size()
	assert_int(played * per_play).is_less_equal(8)
	assert_int(_pool.budget.live_emitters(_pool.now)).is_less_equal(8)
	assert_int(_pool.budget.dropped).is_greater(0)


func test_shake_scales_with_distance() -> void:
	var listener: Node3D = auto_free(Node3D.new())
	add_child(listener)
	_pool.listener = listener
	var shakes: Array[float] = []
	_pool.shake_requested.connect(func(amount: float) -> void: shakes.append(amount))
	_pool.play_at(FxCatalog.EXP_AIR_M, Vector3.ZERO)
	_pool.play_at(FxCatalog.EXP_AIR_M, Vector3(125, 0, 0))
	_pool.play_at(FxCatalog.EXP_AIR_M, Vector3(1000, 0, 0))
	assert_int(shakes.size()).is_equal(2)
	assert_float(shakes[0]).is_equal_approx(0.45, 0.001)
	assert_float(shakes[1]).is_equal_approx(0.225, 0.001)


func test_no_nodes_created_while_playing() -> void:
	var created: Array[int] = [0]
	var counter: Callable = func(_n: Node) -> void: created[0] += 1
	get_tree().node_added.connect(counter)
	for i: int in 300:
		_pool.advance(0.05)
		for id: StringName in _pool.effect_ids():
			_pool.play_at(id, Vector3(i, 0, 0))
	get_tree().node_added.disconnect(counter)
	assert_int(created[0]).is_equal(0)


func _first_emitters(id: StringName) -> Array[GPUParticles3D]:
	var root: Node = _pool.get_node(^"Instances").get_node(NodePath("%s_0" % id))
	var list: Array[GPUParticles3D] = []
	for child: Node in root.get_children():
		if child is GPUParticles3D:
			list.append(child)
	return list


func _lights_under(id: StringName) -> int:
	var root: Node = _pool.get_node(^"Instances").get_node(NodePath("%s_0" % id))
	return root.find_children("*", "OmniLight3D", false, false).size()


func _light_of(id: StringName) -> OmniLight3D:
	var root: Node = _pool.get_node(^"Instances").get_node(NodePath("%s_0" % id))
	return root.find_children("*", "OmniLight3D", false, false)[0]
