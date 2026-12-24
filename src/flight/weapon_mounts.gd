# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
class_name WeaponMounts
extends RefCounted
## Stores hung under an aircraft (M4-12, art bible §7): one MultiMeshInstance3D under the model draws
## every visible store of the secondary weapon in one draw call. Stores sit in symmetric pairs,
## ordered from the centre outwards; firing hides the outermost pair member first, so the drawn
## count always equals the ammo left (capped at `WeaponDef.max_visible_stores`).
##
## Hardpoints come from `AircraftDef.hardpoints` (model space, one per side, inner first; mirrored
## to the other wing) or, when that is empty, from the model's bounds: missiles under the outer
## wing, bombs close to the fuselage. Stores are culled beyond `draw_distance` (the aircraft's LOD1
## switch), so distant aircraft cost no extra draw call. Presentation only: no gameplay state.

const NODE_NAME: StringName = &"WeaponMounts"
## Fractions of the half span for automatic hardpoints, inner first.
const MISSILE_SPAN_FRACTIONS: Array[float] = [0.36, 0.56]
const BOMB_SPAN_FRACTIONS: Array[float] = [0.12, 0.24]
## Pylon height as a fraction of the model's height above its lowest point (about the wing root).
const PYLON_HEIGHT_FRACTION: float = 0.25

var instance: MultiMeshInstance3D
## Stores the model shows at full ammo.
var slots: int = 0


## Builds (or rebuilds) the stores of `weapon` with `ammo` rounds under `model`. A previous mount
## node under the model is removed. No stores for a null weapon, a weapon without a model or no ammo.
func build(
	model: Node3D,
	weapon: WeaponDef,
	ammo: int,
	team: Team.Faction,
	hardpoints: PackedVector3Array,
	draw_distance: float = 0.0
) -> void:
	clear(model)
	if weapon == null or ammo <= 0 or weapon.max_visible_stores <= 0:
		return
	var mesh: Mesh = WeaponModels.mesh_of(weapon.store_model(team))
	if mesh == null:
		return
	slots = mini(ammo, weapon.max_visible_stores)
	var spots: Array[Vector3] = positions(model_bounds(model), weapon.kind, slots, hardpoints)
	var multimesh: MultiMesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = spots.size()
	for i: int in spots.size():
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, spots[i]))
	instance = MultiMeshInstance3D.new()
	instance.name = NODE_NAME
	instance.multimesh = multimesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.visibility_range_end = maxf(draw_distance, 0.0)
	model.add_child(instance)
	set_remaining(ammo)


## Shows `remaining` stores (capped at the slots); the outermost go first.
func set_remaining(remaining: int) -> void:
	if instance == null:
		return
	instance.multimesh.visible_instance_count = clampi(remaining, 0, slots)
	instance.visible = remaining > 0


## Stores currently drawn.
func visible_count() -> int:
	if instance == null or not instance.visible:
		return 0
	return instance.multimesh.visible_instance_count


func clear(model: Node3D) -> void:
	var old: Node = model.get_node_or_null(NodePath(NODE_NAME))
	if old != null:
		model.remove_child(old)
		old.queue_free()
	instance = null
	slots = 0


## `count` store positions in model space, inner pair first, alternating right (+X) then left. An
## odd count puts the last store on the centre line.
static func positions(bounds: AABB, kind: WeaponDef.Kind, count: int, hardpoints: PackedVector3Array) -> Array[Vector3]:
	var sides: Array[Vector3] = []
	if not hardpoints.is_empty():
		for point: Vector3 in hardpoints:
			sides.append(Vector3(absf(point.x), point.y, point.z))
	else:
		var half_span: float = bounds.size.x * 0.5
		var y: float = bounds.position.y + bounds.size.y * PYLON_HEIGHT_FRACTION
		var z: float = bounds.get_center().z
		var fractions: Array[float] = BOMB_SPAN_FRACTIONS if kind == WeaponDef.Kind.BOMB else MISSILE_SPAN_FRACTIONS
		for fraction: float in fractions:
			sides.append(Vector3(half_span * fraction, y, z))
	var out: Array[Vector3] = []
	var pair: int = 0
	while out.size() + 1 < count and pair < sides.size():
		var spot: Vector3 = sides[pair]
		out.append(spot)
		out.append(Vector3(-spot.x, spot.y, spot.z))
		pair += 1
	if out.size() < count and not sides.is_empty():
		var inner: Vector3 = sides[0]
		out.append(Vector3(0.0, inner.y, inner.z))
	return out


## Bounds of every mesh under `model`, in the model's local space.
static func model_bounds(model: Node3D) -> AABB:
	var bounds: AABB = AABB()
	var first: bool = true
	var to_model: Transform3D = model.global_transform.affine_inverse() if model.is_inside_tree() else Transform3D()
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_node: MeshInstance3D = node as MeshInstance3D
		if mesh_node.mesh == null or mesh_node.name == NODE_NAME:
			continue
		var local: Transform3D = _relative(model, mesh_node, to_model)
		var box: AABB = local * mesh_node.get_aabb()
		bounds = box if first else bounds.merge(box)
		first = false
	return bounds


static func _relative(model: Node3D, mesh_node: MeshInstance3D, to_model: Transform3D) -> Transform3D:
	if model.is_inside_tree():
		return to_model * mesh_node.global_transform
	var xform: Transform3D = Transform3D()
	var node: Node = mesh_node
	while node != null and node != model:
		if node is Node3D:
			xform = (node as Node3D).transform * xform
		node = node.get_parent()
	return xform
