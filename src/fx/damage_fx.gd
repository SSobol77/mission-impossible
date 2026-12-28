# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Continuous damage states of one aircraft (docs/assets/12 §2, M8-66). They are the only sign of damage: the paint
## of the clan never changes. The worse the damage, the stronger the picture:
##
## | HP | Picture |
## |---|---|
## | below 75 % | thin light smoke (FX-DMG-HAZE) |
## | below 50 % | dark smoke (FX-DMG-SMOKE), denser with every hit |
## | below 25 % | flames at the engine (FX-DMG-FIRE), more with every hit, dense black smoke |
## | below 10 % | the aircraft is ablaze (FX-DMG-BLAZE): large flames along the fuselage |
##
## Child of the aircraft, created when the aircraft is watched by `CombatFx` (spawn time). Emitters run in world
## space so the smoke trails behind. Particles are held in the shared `FxBudget` while emitting (cosmetic: soft cap).
## Lifetimes are short: at 60 m/s an older particle is a lonely dot far behind the plume.
## An emitter is visible only while it emits and for one lifetime after (its last particles
## fading): a visible GPUParticles3D is a draw call even with no live particle (M6-06).
class_name DamageFx
extends Node3D

const HAZE_RATIO: float = 0.75
const SMOKE_RATIO: float = 0.5
const FIRE_RATIO: float = 0.25
const BLAZE_RATIO: float = 0.1
## Share of the particles at the start of a stage; it grows to 1 at the start of the next stage.
const FIRST_SHARE: float = 0.5

var aircraft: Aircraft
var pool: FxPool
var haze: GPUParticles3D
var smoke: GPUParticles3D
var fire: GPUParticles3D
var blaze: GPUParticles3D
## Closed trail of smoke and flames drawn by a shader; the particles add loose puffs that stay behind.
var plume: DamagePlume

var _on: Dictionary[GPUParticles3D, bool] = {}
var _hide_at: Dictionary[GPUParticles3D, float] = {}
var _shown_ratio: float = -1.0


func setup(p_aircraft: Aircraft, p_pool: FxPool) -> void:
	aircraft = p_aircraft
	pool = p_pool
	name = "DamageFx"
	position = Vector3(0.0, 0.2, -2.8)
	haze = _emitter(
		(
			FxLayer
			. make(10, 0.6, FxCatalog.SMOKE_THIN)
			. size(0.5, 1.1, 0.5)
			. speed(0.3, 1.2)
			. pull(Vector3(0, 0.8, 0), 1.0)
			. burst(0.0)
		)
	)
	smoke = _emitter(
		(
			FxLayer
			. make(28, 1.1, FxCatalog.SMOKE_DARK)
			. size(1.6, 3.4, 0.5)
			. speed(0.5, 2.0)
			. pull(Vector3(0, 1.0, 0), 1.0)
			. burst(0.0)
		)
	)
	fire = _emitter(
		(
			FxLayer
			. make(16, 0.22, FxCatalog.FIRE)
			. size(0.8, 1.6, 0.6)
			. speed(0.5, 2.0)
			. pull(Vector3(0, 0.5, 0))
			. glow()
			. burst(0.0)
		)
	)
	blaze = _emitter(
		(
			FxLayer
			. make(20, 0.3, FxCatalog.FIRE)
			. size(1.6, 3.0, 0.5)
			. speed(0.5, 3.0)
			. pull(Vector3(0, 1.0, 0))
			. spread_from(1.6)
			. glow()
			. burst(0.0)
		)
	)
	blaze.position.z = 2.0
	plume = DamagePlume.new()
	add_child(plume)
	aircraft.add_child(self)


func _process(_delta: float) -> void:
	update_state()


func update_state() -> void:
	# A parked (pooled) aircraft shows no damage state and frees its budget hold.
	var ratio: float = 1.0 if aircraft.is_destroyed() or not aircraft.active else aircraft.health.ratio()
	_set_emitting(haze, ratio < HAZE_RATIO and ratio >= SMOKE_RATIO)
	_set_emitting(smoke, ratio < SMOKE_RATIO)
	_set_emitting(fire, ratio < FIRE_RATIO)
	_set_emitting(blaze, ratio < BLAZE_RATIO)
	haze.amount_ratio = share(ratio, HAZE_RATIO, SMOKE_RATIO)
	smoke.amount_ratio = share(ratio, SMOKE_RATIO, FIRE_RATIO)
	fire.amount_ratio = share(ratio, FIRE_RATIO, BLAZE_RATIO)
	if not is_equal_approx(ratio, _shown_ratio):
		_shown_ratio = ratio
		var steady: bool = Settings.get_value(&"accessibility", &"reduce_flashes")
		plume.show_damage(ratio, steady)


## Share of an emitter's particles at `ratio` of the HP, for a stage that starts at `from` and is full at `to`.
static func share(ratio: float, from: float, to: float) -> float:
	return clampf(remap(ratio, from, to, FIRST_SHARE, 1.0), FIRST_SHARE, 1.0)


func is_hazing() -> bool:
	return _on[haze]


func is_smoking() -> bool:
	return _on[smoke]


func is_burning() -> bool:
	return _on[fire]


func is_ablaze() -> bool:
	return _on[blaze]


func _set_emitting(emitter: GPUParticles3D, on: bool) -> void:
	if on == _on[emitter]:
		if emitter.visible and not on and pool.now >= _hide_at[emitter]:
			emitter.visible = false
		return
	if on and not pool.budget.hold(emitter.amount, pool.now, false):
		return
	if on:
		emitter.visible = true
	else:
		pool.budget.unhold(emitter.amount)
		_hide_at[emitter] = pool.now + emitter.lifetime
	_on[emitter] = on
	emitter.emitting = on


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
	add_child(particles)
	_on[particles] = false
	_hide_at[particles] = 0.0
	return particles
