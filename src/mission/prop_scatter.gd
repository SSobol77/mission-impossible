# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Renders many copies of one prop as a single MultiMesh (one draw call per prop type).
##
## `instances` is a flat array of 5 floats per copy: x, y, z (world metres), yaw (degrees) and
## uniform scale. It is produced by map generators/editors; the prop scene must contain one
## MeshInstance3D whose mesh is used for all copies (material comes with the mesh surface).
class_name PropScatter
extends MultiMeshInstance3D

const FLOATS_PER_INSTANCE: int = 5

@export var prop_scene: PackedScene
@export var instances: PackedFloat32Array = PackedFloat32Array()


func _ready() -> void:
	rebuild()


## (Re)creates the MultiMesh from `prop_scene` and `instances`. Returns the instance count.
func rebuild() -> int:
	var mesh: Mesh = extract_mesh(prop_scene)
	if mesh == null:
		push_error("PropScatter %s: prop scene has no MeshInstance3D" % name)
		multimesh = null
		return 0
	if instances.size() % FLOATS_PER_INSTANCE != 0:
		push_error("PropScatter %s: instances size %d is not a multiple of 5" % [name, instances.size()])
	var count: int = instances.size() / FLOATS_PER_INSTANCE
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	for i: int in count:
		mm.set_instance_transform(i, instance_transform(i))
	multimesh = mm
	return count


## Transform of instance `i` from the packed data.
func instance_transform(i: int) -> Transform3D:
	var o: int = i * FLOATS_PER_INSTANCE
	var basis: Basis = Basis(Vector3.UP, deg_to_rad(instances[o + 3])).scaled(Vector3.ONE * instances[o + 4])
	return Transform3D(basis, Vector3(instances[o], instances[o + 1], instances[o + 2]))


## First mesh found in the instantiated scene (the instance is freed immediately).
static func extract_mesh(scene: PackedScene) -> Mesh:
	if scene == null:
		return null
	var root: Node = scene.instantiate()
	var mesh: Mesh = null
	var found: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		mesh = (root as MeshInstance3D).mesh
	elif not found.is_empty():
		mesh = (found[0] as MeshInstance3D).mesh
	root.free()
	return mesh
