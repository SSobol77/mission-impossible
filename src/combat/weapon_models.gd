# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
class_name WeaponModels
extends RefCounted
## Meshes of the WP-* weapon models (M4-12, art bible §7, `tools/gen_weapon_models.py`). A model file
## holds one `Body` mesh with the palette material; stores on aircraft and the in-flight pools draw
## that mesh through MultiMeshes, so each model is instantiated once and its mesh cached by path.

const IR_MISSILE_BLUE: String = "res://assets/weapons/blue/msl_ir/wp_blu_msl_ir.glb"
const BOMB_250: String = "res://assets/weapons/neutral/bomb_250/wp_neu_bomb_250.glb"

static var _cache: Dictionary[String, Mesh] = {}


## The first mesh of `scene` (cached by resource path); null for a null scene or one without a mesh.
static func mesh_of(scene: PackedScene) -> Mesh:
	if scene == null:
		return null
	var key: String = scene.resource_path
	if not key.is_empty() and _cache.has(key):
		return _cache[key]
	var root: Node = scene.instantiate()
	var found: Mesh = null
	var meshes: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		meshes.push_front(root)
	for node: Node in meshes:
		var instance: MeshInstance3D = node as MeshInstance3D
		if instance.mesh != null:
			found = instance.mesh
			break
	root.free()
	if not key.is_empty():
		_cache[key] = found
	return found


## The mesh of the model at `path`, or null when the file does not exist.
static func mesh_at(path: String) -> Mesh:
	if not ResourceLoader.exists(path):
		return null
	var scene: PackedScene = load(path)
	return mesh_of(scene)
