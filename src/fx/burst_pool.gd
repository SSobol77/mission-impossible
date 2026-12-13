# SPDX-License-Identifier: GPL-2.0-only
## Fixed set of one-shot GPUParticles3D emitters for one effect, reused round-robin.
##
## All emitters are created in `setup` (scene load), never during combat. `play` moves the oldest
## emitter to the effect position and restarts it, if the shared `FxBudget` admits the burst.
class_name BurstPool
extends Node3D

var effect_id: StringName = &""
var amount: int = 0
var lifetime: float = 0.0
var essential: bool = false
var plays: int = 0

var _budget: FxBudget
var _emitters: Array[GPUParticles3D] = []
var _ends: PackedFloat64Array = PackedFloat64Array()
var _next: int = 0


## `template` is duplicated `size` times; the pool takes ownership of it.
func setup(p_effect_id: StringName, template: GPUParticles3D, size: int, budget: FxBudget, p_essential: bool) -> void:
	effect_id = p_effect_id
	name = String(p_effect_id)
	amount = template.amount
	lifetime = template.lifetime
	essential = p_essential
	_budget = budget
	top_level = true
	for i: int in size:
		var emitter: GPUParticles3D = template if i == 0 else template.duplicate() as GPUParticles3D
		emitter.one_shot = true
		emitter.emitting = false
		emitter.local_coords = false
		add_child(emitter)
		_emitters.append(emitter)
		_ends.append(-1.0)


func size() -> int:
	return _emitters.size()


## Plays one burst at `at` scaled by `scale`; returns false when the budget refused it.
func play(at: Vector3, scale: float, now: float) -> bool:
	var slot: int = _next
	if _ends[slot] > now:
		# The oldest emitter is still burning: its particles are replaced by the new burst.
		_budget.release(amount, _ends[slot])
	if not _budget.try_reserve(amount, lifetime, now, essential):
		return false
	_next = (_next + 1) % _emitters.size()
	_ends[slot] = now + lifetime
	var emitter: GPUParticles3D = _emitters[slot]
	emitter.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * maxf(scale, 0.01)), at)
	emitter.restart()
	plays += 1
	return true


## Number of emitters whose burst is still alive at `now`.
func active(now: float) -> int:
	var count: int = 0
	for end: float in _ends:
		if end > now:
			count += 1
	return count


func emitter(index: int) -> GPUParticles3D:
	return _emitters[index]
