# SPDX-License-Identifier: GPL-2.0-only
## Baseline combat effects built in code (M2-08). Final authored scenes in `assets/fx/` with
## LOW/MEDIUM/HIGH variants replace these in M2-10; ids follow docs/assets/12-vfx-animation-video.md.
class_name FxLibrary
extends RefCounted

const HIT_METAL: StringName = &"fx_hit_metal"
const EXP_AIR_S: StringName = &"fx_exp_air_s"
const EXP_AIR_M: StringName = &"fx_exp_air_m"
const SMOKE_AIR_M: StringName = &"fx_smoke_air_m"
const MSL_LAUNCH: StringName = &"fx_msl_launch"
const FLARE: StringName = &"fx_flare"


## Yellow spark burst on a bullet hit (FX-HIT-METAL): 12 particles, 0.35 s.
static func hit_metal() -> GPUParticles3D:
	var colors: PackedColorArray = PackedColorArray(
		[Color(1, 1, 0.75, 1), Color(1, 0.75, 0.2, 1), Color(1, 0.4, 0.1, 0)]
	)
	return _burst(12, 0.35, _material(18.0, 40.0, 180.0, Vector3(0, -9.8, 0), 0.25, 0.5, colors), true)


## Small air explosion (FX-EXP-AIR-S, missile hit): 28 particles, 0.9 s.
static func exp_air_s() -> GPUParticles3D:
	var colors: PackedColorArray = PackedColorArray(
		[Color(1, 0.95, 0.6, 1), Color(1, 0.55, 0.15, 1), Color(0.3, 0.27, 0.25, 0.7), Color(0.2, 0.2, 0.2, 0)]
	)
	return _burst(28, 0.9, _material(5.0, 16.0, 180.0, Vector3(0, -1, 0), 1.5, 3.2, colors), false)


## Fighter destroyed (FX-EXP-AIR-M baseline): fireball, 48 particles, 1.4 s.
static func exp_air_m() -> GPUParticles3D:
	var colors: PackedColorArray = PackedColorArray(
		[Color(1, 0.95, 0.6, 1), Color(1, 0.5, 0.12, 1), Color(0.35, 0.3, 0.28, 0.8), Color(0.2, 0.2, 0.2, 0)]
	)
	return _burst(48, 1.4, _material(6.0, 22.0, 180.0, Vector3(0, -2, 0), 2.0, 4.5, colors), false)


## Smoke ball after a fighter explosion: 24 particles, 2.5 s, rising slowly.
static func smoke_air_m() -> GPUParticles3D:
	var colors: PackedColorArray = PackedColorArray(
		[Color(0.25, 0.23, 0.22, 0.9), Color(0.4, 0.4, 0.4, 0.6), Color(0.5, 0.5, 0.5, 0)]
	)
	var burst: GPUParticles3D = _burst(24, 2.5, _material(1.0, 5.0, 60.0, Vector3(0, 2.5, 0), 3.0, 6.0, colors), false)
	burst.explosiveness = 0.7
	return burst


## Launch flash and white smoke at the rail (FX-MSL-LAUNCH): 16 particles, 0.5 s.
static func msl_launch() -> GPUParticles3D:
	var colors: PackedColorArray = PackedColorArray(
		[Color(1, 1, 0.9, 1), Color(0.9, 0.9, 0.9, 0.7), Color(0.8, 0.8, 0.8, 0)]
	)
	return _burst(16, 0.5, _material(2.0, 8.0, 50.0, Vector3.ZERO, 0.8, 1.8, colors), false)


## Flares (FX-FLARE): bright magenta-white sparks falling, 12 particles, 2.5 s.
static func flare() -> GPUParticles3D:
	var colors: PackedColorArray = PackedColorArray(
		[Color(1, 0.9, 1, 1), Color(1, 0.45, 0.9, 1), Color(0.7, 0.6, 0.7, 0)]
	)
	var burst: GPUParticles3D = _burst(12, 2.5, _material(8.0, 16.0, 70.0, Vector3(0, -6, 0), 0.6, 1.0, colors), true)
	burst.explosiveness = 0.85
	return burst


static func _burst(amount: int, lifetime: float, material: ParticleProcessMaterial, additive: bool) -> GPUParticles3D:
	var particles: GPUParticles3D = GPUParticles3D.new()
	particles.amount = amount
	particles.lifetime = lifetime
	particles.one_shot = true
	particles.emitting = false
	particles.explosiveness = 0.95
	particles.local_coords = false
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.visibility_aabb = AABB(Vector3(-40, -40, -40), Vector3(80, 80, 80))
	particles.process_material = material
	var draw: StandardMaterial3D = StandardMaterial3D.new()
	draw.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	draw.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	draw.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	draw.vertex_color_use_as_albedo = true
	draw.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	draw.billboard_keep_scale = true
	draw.albedo_texture = _soft_disc()
	var quad: QuadMesh = QuadMesh.new()
	quad.material = draw
	particles.draw_pass_1 = quad
	return particles


## Round sprite with a soft edge, generated (no texture asset); shared by all baseline effects.
static func _soft_disc() -> GradientTexture2D:
	var gradient: Gradient = Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0)])
	var texture: GradientTexture2D = GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 64
	texture.height = 64
	return texture


static func _material(
	speed_min: float,
	speed_max: float,
	spread_deg: float,
	gravity: Vector3,
	scale_min: float,
	scale_max: float,
	colors: PackedColorArray
) -> ParticleProcessMaterial:
	var material: ParticleProcessMaterial = ParticleProcessMaterial.new()
	material.direction = Vector3.UP
	material.spread = spread_deg
	material.initial_velocity_min = speed_min
	material.initial_velocity_max = speed_max
	material.gravity = gravity
	material.damping_min = 2.0
	material.damping_max = 6.0
	material.scale_min = scale_min
	material.scale_max = scale_max
	var gradient: Gradient = Gradient.new()
	var offsets: PackedFloat32Array = PackedFloat32Array()
	for i: int in colors.size():
		offsets.append(float(i) / float(colors.size() - 1))
	gradient.offsets = offsets
	gradient.colors = colors
	var ramp: GradientTexture1D = GradientTexture1D.new()
	ramp.gradient = gradient
	material.color_ramp = ramp
	var size_curve: Curve = Curve.new()
	size_curve.add_point(Vector2(0.0, 0.4))
	size_curve.add_point(Vector2(1.0, 1.0))
	var size_texture: CurveTexture = CurveTexture.new()
	size_texture.curve = size_curve
	material.scale_curve = size_texture
	return material
