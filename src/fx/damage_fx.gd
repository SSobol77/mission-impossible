# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Continuous damage states of one aircraft (docs/assets/12 §2): FX-DMG-SMOKE below 50 % HP,
## FX-DMG-FIRE (+ black smoke) below 25 %. Child of the aircraft, created when the aircraft is
## watched by `CombatFx` (spawn time). Emitters run in world space so the smoke trails behind.
## Particles are held in the shared `FxBudget` while emitting (cosmetic: soft cap).
## An emitter is visible only while it emits and for one lifetime after (its last particles
## fading): a visible GPUParticles3D is a draw call even with no live particle (M6-06).
class_name DamageFx
extends Node3D

const SMOKE_RATIO: float = 0.5
const FIRE_RATIO: float = 0.25

var aircraft: Aircraft
var pool: FxPool
var smoke: GPUParticles3D
var fire: GPUParticles3D

var _smoke_on: bool = false
var _fire_on: bool = false
var _smoke_hide_at: float = -1.0
var _fire_hide_at: float = -1.0


func setup(p_aircraft: Aircraft, p_pool: FxPool) -> void:
	aircraft = p_aircraft
	pool = p_pool
	name = "DamageFx"
	position = Vector3(0.0, 0.2, -2.8)
	smoke = _emitter(
		(
			FxLayer
			. make(16, 2.5, FxCatalog.SMOKE_DARK)
			. size(1.0, 2.2, 0.5)
			. speed(0.5, 2.0)
			. pull(Vector3(0, 1.0, 0), 1.0)
			. burst(0.0)
		)
	)
	fire = _emitter(
		FxLayer.make(12, 0.6, FxCatalog.FIRE).size(0.8, 1.6, 0.6).speed(0.5, 2.0).pull(Vector3(0, 0.5, 0)).glow().burst(
			0.0
		)
	)
	add_child(smoke)
	add_child(fire)
	aircraft.add_child(self)


func _process(_delta: float) -> void:
	update_state()


func update_state() -> void:
	# A parked (pooled) aircraft shows no damage state and frees its budget hold.
	var dead: bool = aircraft.is_destroyed() or not aircraft.active
	var ratio: float = aircraft.health.ratio()
	_set_smoke(not dead and ratio < SMOKE_RATIO)
	_set_fire(not dead and ratio < FIRE_RATIO)
	if smoke.visible and not _smoke_on and pool.now >= _smoke_hide_at:
		smoke.visible = false
	if fire.visible and not _fire_on and pool.now >= _fire_hide_at:
		fire.visible = false


func is_smoking() -> bool:
	return _smoke_on


func is_burning() -> bool:
	return _fire_on


func _set_smoke(on: bool) -> void:
	if on == _smoke_on:
		return
	if on and not pool.budget.hold(smoke.amount, pool.now, false):
		return
	if not on:
		pool.budget.unhold(smoke.amount)
	_smoke_on = on
	smoke.emitting = on
	if on:
		smoke.visible = true
	else:
		_smoke_hide_at = pool.now + smoke.lifetime


func _set_fire(on: bool) -> void:
	if on == _fire_on:
		return
	if on and not pool.budget.hold(fire.amount, pool.now, false):
		return
	if not on:
		pool.budget.unhold(fire.amount)
	_fire_on = on
	fire.emitting = on
	if on:
		fire.visible = true
	else:
		_fire_hide_at = pool.now + fire.lifetime


func _emitter(layer: FxLayer) -> GPUParticles3D:
	var particles: GPUParticles3D = GPUParticles3D.new()
	particles.amount = FxTier.scaled_amount(layer.amount, pool.tier)
	particles.lifetime = layer.lifetime
	particles.one_shot = false
	particles.emitting = false
	particles.visible = false
	particles.explosiveness = layer.explosiveness
	particles.local_coords = false
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.visibility_aabb = AABB(Vector3(-60, -60, -60), Vector3(120, 120, 120))
	particles.process_material = FxMaterials.process_material(layer)
	particles.draw_pass_1 = FxMaterials.quad(layer.additive)
	return particles
