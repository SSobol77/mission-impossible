# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## One propeller on the screen at its real revolutions (M8-87), for aircraft with a `PowerPlant`.
##
## A camera with an open shutter sees standing or slow blades as blades and fast ones as arcs, which grow with the
## revolutions until they close to a disc. A screen shows only 30 to 60 single pictures a second: real blades at
## cruising revolutions would jump by more than the gap between two of them and seem to stand still or to run backwards.
## So the blades turn as fast as they really do up to `TRUE_REVS`; above that only the blurred arcs are drawn, whose
## width follows the real revolutions and whose turning stays below `SHOWN_REVS`, slow enough for 30 pictures a second.
##
## Presentation only. The spinner stays solid at every speed. Built once per propeller; meshes are shared.
class_name PropellerVisual
extends RefCounted

const SHADER: Shader = preload("res://src/flight/propeller_blur.gdshader")
## Revolutions per second up to which blades are drawn as they are, and those at which only arcs are left.
const TRUE_REVS: float = 2.0
const ARC_REVS: float = 5.0
## Fastest turning of the arcs on the screen, at FAST_REVS of the propeller.
const SHOWN_REVS: float = 3.4
const FAST_REVS: float = 45.0
## Time the shutter stays open (s): 90 degrees of blur at 1500 rpm.
const SHUTTER_S: float = 0.01
## Light on standing and slow blades: black ones are hard to see against the ground from the camera behind the tail.
const SHEEN: float = 0.6
## Share of the radius that belongs to the spinner and stays solid.
const HUB: float = 0.2
## Blade counts that `blades_of` tells apart, and how clearly the tips must repeat at that count.
const MOST_BLADES: int = 6
const REPEATS: float = 0.75

static var _hubs: Dictionary[Mesh, Mesh] = {}

var blades: MeshInstance3D
var arcs: MeshInstance3D
var _whole: Mesh
var _hub: Mesh
var _material: ShaderMaterial


func _init(p_blades: MeshInstance3D) -> void:
	blades = p_blades
	_whole = blades.mesh
	if not _hubs.has(_whole):
		_hubs[_whole] = hub_of(_whole)
	_hub = _hubs[_whole]
	var tips: Vector2 = blades_of(_whole)
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"blades", tips.x)
	_material.set_shader_parameter(&"first_blade", tips.y)
	_material.set_shader_parameter(&"hub", HUB)
	var disc: QuadMesh = QuadMesh.new()
	disc.size = Vector2.ONE * radius_of(_whole) * 2.0
	arcs = MeshInstance3D.new()
	arcs.name = "Arcs"
	arcs.mesh = disc
	arcs.material_override = _material
	arcs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arcs.visibility_range_begin = blades.visibility_range_begin
	arcs.visibility_range_end = blades.visibility_range_end
	arcs.position = _whole.get_aabb().get_center() * Vector3(0.0, 0.0, 1.0)
	# A child of the blades: the engine animation turns both.
	blades.add_child(arcs)


## Draws the propeller at `revs` real revolutions per second.
func show_revs(revs: float) -> void:
	var share: float = arc_share(revs)
	blades.mesh = _hub if share >= 1.0 else _whole
	_material.set_shader_parameter(&"blur", maxf(revs, 0.0) * SHUTTER_S * TAU)
	_material.set_shader_parameter(&"share", lerpf(SHEEN, 1.0, share))


## 0 = solid blades only, 1 = arcs only.
static func arc_share(revs: float) -> float:
	return clampf(inverse_lerp(TRUE_REVS, ARC_REVS, revs), 0.0, 1.0)


## Revolutions per second on the screen for those of the propeller; grows evenly, so faster always looks faster.
static func shown_revs(revs: float) -> float:
	if revs <= TRUE_REVS:
		return maxf(revs, 0.0)
	return lerpf(TRUE_REVS, SHOWN_REVS, (revs - TRUE_REVS) / (FAST_REVS - TRUE_REVS))


static func radius_of(mesh: Mesh) -> float:
	var box: AABB = mesh.get_aabb()
	return maxf(maxf(box.end.x, box.end.y), -minf(box.position.x, box.position.y))


## Number of blades (x) and the angle of one of them (y, rad), read from the vertices near the tips.
static func blades_of(mesh: Mesh) -> Vector2:
	var tip: float = radius_of(mesh) * 0.6
	var angles: PackedFloat32Array = []
	for surface: int in mesh.get_surface_count():
		var points: PackedVector3Array = mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		for point: Vector3 in points:
			if Vector2(point.x, point.y).length() > tip:
				angles.append(atan2(point.y, point.x))
	for count: int in range(2, MOST_BLADES + 1):
		var sum: Vector2 = Vector2.ZERO
		for angle: float in angles:
			sum += Vector2.from_angle(angle * count)
		if sum.length() > REPEATS * maxi(angles.size(), 1):
			return Vector2(count, sum.angle() / count)
	return Vector2(3.0, 0.0)


## The mesh without its blades: only triangles inside the spinner.
static func hub_of(mesh: Mesh) -> Mesh:
	var limit: float = radius_of(mesh) * HUB
	var out: ArrayMesh = ArrayMesh.new()
	for surface: int in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = []
		if arrays[Mesh.ARRAY_INDEX] != null:
			indices = arrays[Mesh.ARRAY_INDEX]
		else:
			indices = PackedInt32Array(range(points.size()))
		var kept: PackedInt32Array = []
		for i: int in range(0, indices.size(), 3):
			var inside: bool = true
			for corner: int in 3:
				var point: Vector3 = points[indices[i + corner]]
				inside = inside and Vector2(point.x, point.y).length() <= limit
			if inside:
				kept.append_array([indices[i], indices[i + 1], indices[i + 2]])
		if kept.is_empty():
			continue
		arrays[Mesh.ARRAY_INDEX] = kept
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(out.get_surface_count() - 1, mesh.surface_get_material(surface))
	return out
