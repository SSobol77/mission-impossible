# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Pooled combat effects (docs/assets/12 §0–§3): `play(id, transform, scale)`.
##
## For every `FxEffect` of `FxCatalog`, `pool_size` instances are built up front (one one-shot
## GPUParticles3D per layer, optional OmniLight3D on HIGH tier); `play` restarts the oldest
## instance. Nothing is instantiated during combat. Rebuilding happens only when the quality tier
## or the "reduce flashes" option changes (menu action).
## - Budget: each play reserves its particle count for its duration in the shared `FxBudget`
##   (hard cap `max_particles` on the visible count; cosmetic effects stop at the soft cap).
## - Draw calls (M6-06): every visible emitter is one draw call, even after a one-shot burst has
##   ended, so an instance is shown on play and hidden again once its last particle can be gone
##   (`HIDE_AFTER` × duration). Plays also reserve their emitter count against `max_emitters`
##   (QualityProfile.max_fx_emitters; 0 = unlimited).
## - Ground marks (scorch, crater, foam): ring of GROUND_MARKS textured quads, oldest recycled,
##   drawn as one MultiMeshInstance3D per mark kind (at most 3 draw calls instead of 40).
##   Quads instead of Decal nodes, so they also render in the Compatibility renderer.
## - Camera shake: `shake_requested(amount)` scaled linearly by the distance to `listener`.
## Time is presentation time (`_process`), not gameplay time.
class_name FxPool
extends Node3D

signal shake_requested(amount: float)

const GROUND_MARKS: int = 40
const GROUND_MARK_LIFT: float = 0.15
const VISIBILITY_EXTENT: float = 80.0
## An instance stays visible for this multiple of its effect duration: with explosiveness < 1 the
## last particle is emitted up to one lifetime after the layer start.
const HIDE_AFTER: float = 2.0
## Zero-scale transform of a free ground-mark instance (not rasterised).
const HIDDEN_MARK: Transform3D = Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)

@export_range(100, 10000) var max_particles: int = 2000
## Concurrent burst emitters (draw calls); 0 = unlimited.
@export_range(0, 1000) var max_emitters: int = 0

var tier: FxTier.Tier = FxTier.Tier.MEDIUM
var reduce_flashes: bool = false
var budget: FxBudget
var now: float = 0.0
## Shake is computed from the distance to this node (usually the player aircraft or camera).
var listener: Node3D
var marks_used: int = 0

var _effects: Dictionary[StringName, FxEffect] = {}
var _instances: Dictionary[StringName, Array] = {}
var _next: Dictionary[StringName, int] = {}
var _plays: Dictionary[StringName, int] = {}
## Delayed layer starts: parallel arrays (time, emitter).
var _pending_time: PackedFloat64Array = PackedFloat64Array()
var _pending_emitter: Array[GPUParticles3D] = []
var _lights: Array[OmniLight3D] = []
var _light_end: PackedFloat64Array = PackedFloat64Array()
var _light_energy: PackedFloat32Array = PackedFloat32Array()
var _light_span: PackedFloat32Array = PackedFloat32Array()
## One MultiMesh per mark kind; slot i of the ring uses instance i of its kind's MultiMesh.
var _mark_layers: Dictionary[int, MultiMeshInstance3D] = {}
## Kind of each ring slot (FxEffect.Mark.NONE = free).
var _mark_kinds: PackedInt32Array = PackedInt32Array()
var _mark_counts: Dictionary[int, int] = {}
var _next_mark: int = 0
var _root: Node3D
## Instances currently shown (hidden again at `hide_at`).
var _shown: Array[Instance] = []


class Instance:
	var root: Node3D
	var emitters: Array[GPUParticles3D] = []
	var delays: PackedFloat32Array = PackedFloat32Array()
	var light: OmniLight3D
	var amount: int = 0
	var end: float = -1.0
	var hide_at: float = -1.0


func _ready() -> void:
	budget = FxBudget.new(max_particles, FxBudget.DEFAULT_SOFT_RATIO, max_emitters)
	build()


func _process(delta: float) -> void:
	advance(delta)


## (Re)creates every pooled instance for the current tier and flash option.
func build() -> void:
	if _root != null:
		remove_child(_root)
		_root.free()
	_root = Node3D.new()
	_root.name = "Instances"
	_root.top_level = true
	add_child(_root)
	_effects.clear()
	_instances.clear()
	_next.clear()
	_pending_time.clear()
	_pending_emitter.clear()
	_lights.clear()
	_light_end.clear()
	_light_energy.clear()
	_light_span.clear()
	_shown.clear()
	budget = FxBudget.new(max_particles, FxBudget.DEFAULT_SOFT_RATIO, max_emitters)
	for effect: FxEffect in FxCatalog.all():
		_effects[effect.id] = effect
		_instances[effect.id] = _build_instances(effect)
		_next[effect.id] = 0
		if not _plays.has(effect.id):
			_plays[effect.id] = 0
	_build_marks()


func set_quality(p_tier: FxTier.Tier, p_reduce_flashes: bool) -> void:
	if p_tier == tier and p_reduce_flashes == reduce_flashes and _root != null:
		return
	tier = p_tier
	reduce_flashes = p_reduce_flashes
	if is_inside_tree():
		build()


## Changes the concurrent emitter cap without rebuilding (tier changes, M6-06).
func set_emitter_cap(cap: int) -> void:
	max_emitters = maxi(cap, 0)
	if budget != null:
		budget.max_emitters = max_emitters


func effect_ids() -> Array[StringName]:
	return _effects.keys()


func effect(id: StringName) -> FxEffect:
	return _effects.get(id)


func plays(id: StringName) -> int:
	return _plays.get(id, 0)


func pool_size(id: StringName) -> int:
	var list: Array = _instances.get(id, [])
	return list.size()


## Origin of the instance used by the most recent play of `id`.
func last_position(id: StringName) -> Vector3:
	var list: Array = _instances[id]
	var index: int = (_next[id] - 1 + list.size()) % list.size()
	var instance: Instance = list[index]
	return instance.root.global_position


## Emitters of the most recent play of `id` (tests, gallery).
func last_emitters(id: StringName) -> Array[GPUParticles3D]:
	var list: Array = _instances[id]
	var instance: Instance = list[(_next[id] - 1 + list.size()) % list.size()]
	return instance.emitters


func live_particles() -> int:
	return budget.live(now)


## Pooled instances currently shown (their emitters are drawn).
func shown_instances() -> int:
	return _shown.size()


func emitter_count() -> int:
	var count: int = 0
	for id: StringName in _instances:
		for instance: Instance in _instances[id]:
			count += instance.emitters.size()
	return count


## Plays effect `id` with its origin at `xform` (basis orients cones; +Y up), size × `scale`.
## Returns false if the id is unknown or the particle budget refused the play.
func play(id: StringName, xform: Transform3D, scale: float = 1.0) -> bool:
	var effect_def: FxEffect = _effects.get(id)
	if effect_def == null:
		push_warning("FxPool: unknown effect %s" % id)
		return false
	var list: Array = _instances[id]
	var index: int = _next[id]
	var instance: Instance = list[index]
	if instance.end > now:
		budget.release(instance.amount, instance.end)
		_cancel_pending(instance)
	var emitters: int = instance.emitters.size()
	if not budget.try_reserve(instance.amount, effect_def.duration(), now, effect_def.essential, emitters):
		return false
	_next[id] = (index + 1) % list.size()
	_plays[id] += 1
	instance.end = now + effect_def.duration()
	instance.hide_at = now + effect_def.duration() * HIDE_AFTER
	if not instance.root.visible:
		instance.root.visible = true
		_shown.append(instance)
	var s: float = maxf(scale, 0.01)
	instance.root.global_transform = Transform3D(xform.basis.orthonormalized().scaled(Vector3.ONE * s), xform.origin)
	for i: int in instance.emitters.size():
		if instance.delays[i] <= 0.0:
			instance.emitters[i].restart()
		else:
			_pending_time.append(now + instance.delays[i])
			_pending_emitter.append(instance.emitters[i])
	if instance.light != null:
		_flash_light(instance.light, effect_def, s)
	if effect_def.decal != FxEffect.Mark.NONE:
		place_mark(effect_def.decal, xform.origin, effect_def.decal_size * s)
	if effect_def.shake > 0.0 and listener != null and listener.is_inside_tree():
		var d: float = listener.global_position.distance_to(xform.origin)
		var amount: float = effect_def.shake * s * clampf(1.0 - d / (effect_def.shake_radius * s), 0.0, 1.0)
		if amount > 0.0:
			shake_requested.emit(amount)
	return true


## Convenience: play at a world point with an upright basis.
func play_at(id: StringName, at: Vector3, scale: float = 1.0) -> bool:
	return play(id, Transform3D(Basis.IDENTITY, at), scale)


func advance(delta: float) -> void:
	now += delta
	var i: int = 0
	while i < _pending_time.size():
		if _pending_time[i] <= now:
			_pending_emitter[i].restart()
			_pending_time.remove_at(i)
			_pending_emitter.remove_at(i)
			continue
		i += 1
	i = 0
	while i < _shown.size():
		if _shown[i].hide_at <= now:
			_shown[i].root.visible = false
			_shown.remove_at(i)
			continue
		i += 1
	for k: int in _lights.size():
		var light: OmniLight3D = _lights[k]
		if not light.visible:
			continue
		var left: float = _light_end[k] - now
		if left <= 0.0:
			light.visible = false
		else:
			light.light_energy = _light_energy[k] * left / _light_span[k]


## Places a ground mark (scorch/crater/foam) of `size_m` at `at`; the oldest mark is recycled.
func place_mark(kind: FxEffect.Mark, at: Vector3, size_m: float) -> void:
	if _mark_kinds.is_empty() or size_m <= 0.0 or not _mark_layers.has(kind):
		return
	var slot: int = _next_mark
	_next_mark = (_next_mark + 1) % _mark_kinds.size()
	var previous: int = _mark_kinds[slot]
	if previous != FxEffect.Mark.NONE:
		_mark_counts[previous] -= 1
		_set_mark_instance(previous, slot, HIDDEN_MARK)
	_mark_kinds[slot] = kind
	_mark_counts[kind] += 1
	var xform: Transform3D = Transform3D(
		Basis.IDENTITY.scaled(Vector3(size_m, 1.0, size_m)), at + Vector3.UP * GROUND_MARK_LIFT
	)
	_set_mark_instance(kind, slot, xform)
	marks_used += 1


func visible_marks() -> int:
	var count: int = 0
	for kind: int in _mark_kinds:
		if kind != FxEffect.Mark.NONE:
			count += 1
	return count


## Ground-mark MultiMeshInstance3D nodes currently drawn (one draw call each).
func visible_mark_layers() -> int:
	var count: int = 0
	for kind: int in _mark_layers:
		if _mark_layers[kind].visible:
			count += 1
	return count


func _build_instances(effect_def: FxEffect) -> Array:
	var templates: Array[GPUParticles3D] = []
	var delays: PackedFloat32Array = PackedFloat32Array()
	var amount: int = 0
	for layer: FxLayer in effect_def.layers:
		if not effect_def.layer_enabled(layer, tier, reduce_flashes):
			continue
		templates.append(_emitter_for(layer))
		delays.append(layer.delay)
		amount += FxTier.scaled_amount(layer.amount, tier)
	var with_light: bool = tier == FxTier.Tier.HIGH and not reduce_flashes and effect_def.light_energy > 0.0
	var list: Array = []
	for n: int in effect_def.pool_size:
		var instance: Instance = Instance.new()
		instance.root = Node3D.new()
		instance.root.name = "%s_%d" % [effect_def.id, n]
		instance.root.visible = false
		_root.add_child(instance.root)
		for template: GPUParticles3D in templates:
			var emitter: GPUParticles3D = template.duplicate() as GPUParticles3D
			instance.root.add_child(emitter)
			instance.emitters.append(emitter)
		instance.delays = delays
		instance.amount = amount
		if with_light:
			instance.light = OmniLight3D.new()
			instance.light.light_color = effect_def.light_color
			instance.light.omni_range = effect_def.light_range
			instance.light.shadow_enabled = false
			instance.light.visible = false
			instance.root.add_child(instance.light)
			_lights.append(instance.light)
			_light_end.append(-1.0)
			_light_energy.append(effect_def.light_energy)
			_light_span.append(effect_def.light_seconds)
		list.append(instance)
	for template: GPUParticles3D in templates:
		template.free()
	return list


func _flash_light(light: OmniLight3D, effect_def: FxEffect, scale: float) -> void:
	var k: int = _lights.find(light)
	_light_end[k] = now + effect_def.light_seconds
	light.omni_range = effect_def.light_range * scale
	light.light_energy = effect_def.light_energy
	light.visible = true


func _cancel_pending(instance: Instance) -> void:
	var i: int = 0
	while i < _pending_emitter.size():
		if instance.emitters.has(_pending_emitter[i]):
			_pending_time.remove_at(i)
			_pending_emitter.remove_at(i)
			continue
		i += 1


func _emitter_for(layer: FxLayer) -> GPUParticles3D:
	var particles: GPUParticles3D = GPUParticles3D.new()
	particles.amount = FxTier.scaled_amount(layer.amount, tier)
	particles.lifetime = layer.lifetime
	particles.one_shot = true
	particles.emitting = false
	particles.explosiveness = layer.explosiveness
	particles.local_coords = false
	particles.position = layer.offset
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.visibility_aabb = AABB(Vector3.ONE * -VISIBILITY_EXTENT, Vector3.ONE * VISIBILITY_EXTENT * 2.0)
	particles.process_material = FxMaterials.process_material(layer)
	particles.draw_pass_1 = FxMaterials.quad(layer.additive)
	return particles


func _build_marks() -> void:
	_mark_layers.clear()
	_mark_counts.clear()
	_next_mark = 0
	_mark_kinds = PackedInt32Array()
	_mark_kinds.resize(GROUND_MARKS)
	_mark_kinds.fill(FxEffect.Mark.NONE)
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2.ONE
	for kind: int in [FxEffect.Mark.SCORCH, FxEffect.Mark.CRATER, FxEffect.Mark.FOAM]:
		var multimesh: MultiMesh = MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = plane
		multimesh.instance_count = GROUND_MARKS
		for i: int in GROUND_MARKS:
			multimesh.set_instance_transform(i, HIDDEN_MARK)
		var layer: MultiMeshInstance3D = MultiMeshInstance3D.new()
		layer.name = "GroundMarks%d" % kind
		layer.multimesh = multimesh
		layer.material_override = FxMaterials.ground_mark(kind as FxEffect.Mark)
		layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		layer.visible = false
		_root.add_child(layer)
		_mark_layers[kind] = layer
		_mark_counts[kind] = 0


func _set_mark_instance(kind: int, slot: int, xform: Transform3D) -> void:
	var layer: MultiMeshInstance3D = _mark_layers[kind]
	layer.multimesh.set_instance_transform(slot, xform)
	layer.visible = _mark_counts[kind] > 0
