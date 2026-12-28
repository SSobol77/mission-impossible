# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Shows the woods of a map (`WoodsDef`, M8-71): patches of forest, trees and bushes, one MultiMesh per kind and
## tile, so the renderer leaves out the tiles behind the camera.
class_name MapWoods
extends Node3D

const TILE: float = 1600.0
const NODE_NAME: StringName = &"Woods"


## Adds the woods to an instantiated map scene; returns null for maps without woods.
static func add_to(map: Node3D) -> MapWoods:
	var def: WoodsDef = WoodsDef.of_map(map)
	if def == null:
		return null
	var woods: MapWoods = MapWoods.new()
	woods.name = NODE_NAME
	woods._plant(def)
	map.add_child(woods)
	return woods


func _plant(def: WoodsDef) -> void:
	for kind: int in def.props.size():
		var mesh: Mesh = PropScatter.extract_mesh(def.props[kind])
		var tiles: Dictionary[Vector2i, Array] = {}
		for i: int in def.count_of(kind):
			var foot: Vector4 = def.place(kind, i)
			var tile: Vector2i = Vector2i(roundi(foot.x / TILE), roundi(foot.z / TILE))
			if not tiles.has(tile):
				tiles[tile] = []
			tiles[tile].append(i)
		for tile: Vector2i in tiles:
			var multimesh: MultiMesh = MultiMesh.new()
			multimesh.transform_format = MultiMesh.TRANSFORM_3D
			multimesh.mesh = mesh
			multimesh.instance_count = tiles[tile].size()
			for n: int in tiles[tile].size():
				var index: int = tiles[tile][n]
				multimesh.set_instance_transform(n, def.transform_of(kind, index))
			var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
			node.name = "Wood%d_%d_%d" % [kind, tile.x + 8, tile.y + 8]
			node.multimesh = multimesh
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(node)
