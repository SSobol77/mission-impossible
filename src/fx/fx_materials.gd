# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Shared generated resources of the effect library: particle process materials, billboard quads
## with a soft round sprite, and ground-mark materials. No texture files: sprites are
## GradientTexture2D, so the library has no binary assets until authored flipbooks arrive (M7).
class_name FxMaterials
extends RefCounted

static var _disc: GradientTexture2D
static var _quads: Dictionary[bool, QuadMesh] = {}


static func soft_disc() -> GradientTexture2D:
	if _disc == null:
		_disc = radial([0.0, 0.55, 1.0], [Color(1, 1, 1, 1), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0)])
	return _disc


static func radial(offsets: PackedFloat32Array, colors: PackedColorArray, size: int = 64) -> GradientTexture2D:
	var gradient: Gradient = Gradient.new()
	gradient.offsets = offsets
	gradient.colors = colors
	var texture: GradientTexture2D = GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = size
	texture.height = size
	return texture


## Billboard quad (1 m, scaled per particle), additive or alpha-blended.
static func quad(additive: bool) -> QuadMesh:
	if _quads.has(additive):
		return _quads[additive]
	var draw: StandardMaterial3D = StandardMaterial3D.new()
	draw.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	draw.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	draw.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	draw.vertex_color_use_as_albedo = true
	draw.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	draw.billboard_keep_scale = true
	draw.albedo_texture = soft_disc()
	var mesh: QuadMesh = QuadMesh.new()
	mesh.material = draw
	_quads[additive] = mesh
	return mesh


static func process_material(layer: FxLayer) -> ParticleProcessMaterial:
	var material: ParticleProcessMaterial = ParticleProcessMaterial.new()
	material.direction = layer.direction
	material.spread = layer.spread_deg
	material.initial_velocity_min = layer.speed_min
	material.initial_velocity_max = layer.speed_max
	material.gravity = layer.gravity
	material.damping_min = layer.damping * 0.5
	material.damping_max = layer.damping
	material.scale_min = layer.size_min
	material.scale_max = layer.size_max
	if layer.emission_radius > 0.0:
		material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		material.emission_sphere_radius = layer.emission_radius
	var gradient: Gradient = Gradient.new()
	var offsets: PackedFloat32Array = PackedFloat32Array()
	for i: int in layer.colors.size():
		offsets.append(float(i) / float(maxi(layer.colors.size() - 1, 1)))
	gradient.offsets = offsets
	gradient.colors = layer.colors
	var ramp: GradientTexture1D = GradientTexture1D.new()
	ramp.gradient = gradient
	material.color_ramp = ramp
	var curve: Curve = Curve.new()
	curve.add_point(Vector2(0.0, layer.grow_from))
	curve.add_point(Vector2(1.0, 1.0))
	var curve_texture: CurveTexture = CurveTexture.new()
	curve_texture.curve = curve
	material.scale_curve = curve_texture
	return material


## Flat ground mark (1 m plane, scaled by the pool): scorch, crater ring or foam ring.
static func ground_mark(kind: FxEffect.Mark) -> StandardMaterial3D:
	var texture: GradientTexture2D
	match kind:
		FxEffect.Mark.CRATER:
			texture = radial(
				[0.0, 0.45, 0.62, 0.8, 1.0],
				[
					Color(0.12, 0.1, 0.08, 0.95),
					Color(0.2, 0.16, 0.12, 0.9),
					Color(0.33, 0.27, 0.2, 0.8),
					Color(0.15, 0.12, 0.1, 0.5),
					Color(0, 0, 0, 0)
				],
				128
			)
		FxEffect.Mark.FOAM:
			texture = radial(
				[0.0, 0.5, 0.7, 0.85, 1.0],
				[
					Color(1, 1, 1, 0.0),
					Color(1, 1, 1, 0.15),
					Color(1, 1, 1, 0.8),
					Color(1, 1, 1, 0.3),
					Color(1, 1, 1, 0)
				],
				128
			)
		_:
			texture = radial(
				[0.0, 0.5, 1.0], [Color(0.06, 0.05, 0.04, 0.9), Color(0.1, 0.08, 0.06, 0.6), Color(0, 0, 0, 0)], 128
			)
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_texture = texture
	material.render_priority = -1
	return material
