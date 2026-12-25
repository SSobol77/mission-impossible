# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Solid parts of every map (M8-36): `collision.tres` beside each map.tscn and one ground grid per terrain.
##
##   godot --headless --path . -s tools/gen_collision_maps.gd               # write
##   godot --headless --path . -s tools/gen_collision_maps.gd -- --check    # compare, exit code 1 when stale
##   ... -- m03 green_plateau                                               # only these maps
extends SceneTree

const MAP_ROOTS: PackedStringArray = ["res://content/missions", "res://content/maps"]
const GROUND_PATH: String = "res://content/maps/ground/%s.tres"
const GROUND_CELL: float = 25.0
const FLOOR_CELL: float = 60.0
## The grids reach this far beyond the mission area.
const EDGE: float = 400.0
## Props this far outside the mission area still count.
const OUTSIDE: float = 50.0
## Clearance over the ground and over the top of an obstacle, and how steep the way up and down is. Buildings get a
## steep one, so that a tower does not lift everybody who attacks something near it.
const FLOOR_CLEARANCE: float = 16.0
const FLOOR_SLOPE: float = 0.22
const TOP_CLEARANCE: float = 7.0
const TOP_SLOPE: float = 0.5
## Lower things (bushes, fences, crates, wrecks) do not stop an aircraft.
const MIN_HEIGHT: float = 5.5
const MIN_CELL: float = 1.0
const MAX_CELLS: float = 48.0
## Larger meshes are ground, water and roads.
const GROUND_MESH_SIZE: float = 700.0
## Triangles that face up at least this much have solid matter below them.
const FACES_UP: float = 0.05

var _check: bool = false
var _stale: PackedStringArray = PackedStringArray()
## Ground grids by terrain name.
var _grounds: Dictionary[String, TerrainFloorDef] = {}


func _initialize() -> void:
	await process_frame
	var only: PackedStringArray = OS.get_cmdline_user_args()
	_check = only.has("--check")
	if _check:
		only.remove_at(only.find("--check"))
	for dir: String in MAP_ROOTS:
		for key: String in DirAccess.get_directories_at(dir):
			var path: String = "%s/%s/map.tscn" % [dir, key]
			if ResourceLoader.exists(path) and (only.is_empty() or only.has(key)):
				_do_map(path)
	for path: String in _stale:
		printerr("stale: %s (run tools/gen_collision_maps.gd)" % path)
	print("collision maps: %s" % ("%d stale" % _stale.size() if _check else "written"))
	quit(1 if _check and not _stale.is_empty() else 0)


func _do_map(path: String) -> void:
	var map: Node3D = (load(path) as PackedScene).instantiate()
	root.add_child(map)
	var bounds: MissionBoundsDef = map.get_meta(&"bounds")
	var ground_path: String = ""
	var ground: TerrainFloorDef = TerrainFloorDef.of_map(map, &"relief")
	if ground != null:
		ground_path = ground.resource_path
	else:
		var terrain: String = _terrain_name(map)
		ground_path = GROUND_PATH % terrain
		if not _grounds.has(terrain):
			_grounds[terrain] = _ground_grid(map, bounds)
			_store(ground_path, _grid_text(_grounds[terrain]))
		ground = _grounds[terrain]
	var shapes: Array[ObstacleShapeDef] = []
	var obstacles: PackedFloat32Array = PackedFloat32Array()
	_collect(map, bounds, shapes, obstacles)
	var given: TerrainFloorDef = TerrainFloorDef.of_map(map, &"flight_floor")
	var floor_grid: TerrainFloorDef = _flight_floor(ground, given, shapes, obstacles)
	var out: String = path.get_base_dir().path_join(CollisionMapDef.FILE_NAME)
	_store(out, _map_text(ground_path, given, floor_grid, shapes, obstacles))
	print("%s: %d obstacles, %d shapes" % [out, obstacles.size() / 6, shapes.size()])
	map.free()


## Writes the file, or with --check notes a difference.
func _store(path: String, text: String) -> void:
	if _check:
		if FileAccess.get_file_as_string(path) != text:
			_stale.append(path)
		return
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


# --- Ground ------------------------------------------------------------------------------------------


## "testmap" from the node env_neu_testmap_terrain_00.
func _terrain_name(map: Node) -> String:
	var chunk: Node = map.find_child("env_neu_*_terrain_00", true, false)
	return String(chunk.name).trim_prefix("env_neu_").trim_suffix("_terrain_00")


func _ground_grid(map: Node3D, bounds: MissionBoundsDef) -> TerrainFloorDef:
	var chunks: Array[MeshInstance3D] = []
	var solids: Array[TriangleMesh] = []
	for node: Node in map.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = node as MeshInstance3D
		if mesh.get_aabb().size.x > GROUND_MESH_SIZE and mesh.name != &"Roads":
			chunks.append(mesh)
			solids.append(mesh.mesh.generate_triangle_mesh())
	var grid: TerrainFloorDef = _empty_grid(bounds, GROUND_CELL)
	for at: int in grid.heights.size():
		var x: float = grid.origin.x + (at % grid.columns) * GROUND_CELL
		var z: float = grid.origin.y + (at / grid.columns) * GROUND_CELL
		var height: float = -INF
		for i: int in chunks.size():
			var box: AABB = chunks[i].global_transform * chunks[i].get_aabb()
			if Rect2(box.position.x, box.position.z, box.size.x, box.size.z).grow(0.1).has_point(Vector2(x, z)):
				# A little beside the corner of the mesh, because a ray can slip through an edge.
				height = maxf(height, _surface(chunks[i], solids[i], x + 0.013, z + 0.017))
		assert(height > -INF, "no ground at %s %s" % [x, z])
		grid.heights[at] = snappedf(height, 0.1)
	return grid


func _surface(chunk: MeshInstance3D, solid: TriangleMesh, x: float, z: float) -> float:
	var from: Vector3 = chunk.to_local(Vector3(x, 2000.0, z))
	var hit: Dictionary = solid.intersect_ray(from, Vector3.DOWN)
	if hit.is_empty():
		return -INF
	var point: Vector3 = hit["position"]
	return chunk.to_global(point).y


func _empty_grid(bounds: MissionBoundsDef, cell: float) -> TerrainFloorDef:
	var grid: TerrainFloorDef = TerrainFloorDef.new()
	grid.cell_size = cell
	grid.origin = bounds.rect().position - Vector2.ONE * EDGE
	grid.columns = ceili((bounds.size.x + 2.0 * EDGE) / cell) + 1
	grid.heights.resize(grid.columns * (ceili((bounds.size.y + 2.0 * EDGE) / cell) + 1))
	return grid


# --- Flight floor --------------------------------------------------------------------------------------


## Ground plus clearance (or the grid that the map already has), raised over tall obstacles, with gentle slopes.
func _flight_floor(
	ground: TerrainFloorDef, given: TerrainFloorDef, shapes: Array[ObstacleShapeDef], obstacles: PackedFloat32Array
) -> TerrainFloorDef:
	var grid: TerrainFloorDef = TerrainFloorDef.new()
	if given != null:
		grid.origin = given.origin
		grid.cell_size = given.cell_size
		grid.columns = given.columns
		grid.heights = given.heights.duplicate()
	else:
		var extent: float = (ground.columns - 1) * ground.cell_size
		grid.origin = ground.origin
		grid.cell_size = FLOOR_CELL
		grid.columns = ceili(extent / FLOOR_CELL) + 1
		grid.heights.resize(grid.columns * grid.columns)
		for at: int in grid.heights.size():
			grid.heights[at] = _peak(ground, _point(grid, at)) + FLOOR_CLEARANCE
	if given == null:
		_soften(grid, FLOOR_SLOPE)
	var tops: TerrainFloorDef = grid.duplicate()
	var raised: bool = given == null
	for i: int in obstacles.size() / 6:
		var shape: ObstacleShapeDef = shapes[int(obstacles[i * 6 + 5])]
		var place: Vector2 = Vector2(obstacles[i * 6], obstacles[i * 6 + 2])
		var top: float = obstacles[i * 6 + 1] + shape.top * obstacles[i * 6 + 4] + TOP_CLEARANCE
		if top <= grid.height_at(place.x, place.y):
			continue
		var reach: float = shape.reach * obstacles[i * 6 + 4] + FLOOR_CELL
		for at: int in tops.heights.size():
			if tops.heights[at] < top and _point(tops, at).distance_to(place) <= reach:
				tops.heights[at] = top
				raised = true
	if not raised:
		return given
	_soften(tops, TOP_SLOPE)
	return tops


func _point(grid: TerrainFloorDef, at: int) -> Vector2:
	return grid.origin + Vector2(at % grid.columns, at / grid.columns) * grid.cell_size


func _peak(ground: TerrainFloorDef, at: Vector2) -> float:
	var peak: float = -INF
	for dx: int in range(-2, 3):
		for dz: int in range(-2, 3):
			peak = maxf(peak, ground.height_at(at.x + dx * FLOOR_CELL * 0.25, at.y + dz * FLOOR_CELL * 0.25))
	return peak


## Distance transform in two sweeps: no slope of the grid is steeper than `slope`.
func _soften(grid: TerrainFloorDef, slope: float) -> void:
	var rows: int = grid.heights.size() / grid.columns
	var drop: float = slope * grid.cell_size
	var before: Array[Vector2i] = [Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]
	for sweep: int in 2:
		for step: int in grid.heights.size():
			var at: int = step if sweep == 0 else grid.heights.size() - 1 - step
			for offset: Vector2i in before:
				var i: int = at % grid.columns + (offset.x if sweep == 0 else -offset.x)
				var j: int = at / grid.columns + (offset.y if sweep == 0 else -offset.y)
				if i >= 0 and i < grid.columns and j >= 0 and j < rows:
					var lowest: float = grid.heights[j * grid.columns + i] - drop * Vector2(offset).length()
					grid.heights[at] = maxf(grid.heights[at], lowest)
	for at: int in grid.heights.size():
		grid.heights[at] = snappedf(grid.heights[at], 0.1)


# --- Obstacles -------------------------------------------------------------------------------------------


## Only what an aircraft can reach: the map continues behind the edge of the mission area.
func _collect(
	map: Node3D, bounds: MissionBoundsDef, shapes: Array[ObstacleShapeDef], obstacles: PackedFloat32Array
) -> void:
	var area: Rect2 = bounds.rect().grow(OUTSIDE)
	for node: Node in map.find_children("*", "PropScatter", true, false):
		var scatter: PropScatter = node as PropScatter
		var mesh: Mesh = PropScatter.extract_mesh(scatter.prop_scene)
		var index: int = -1
		for i: int in scatter.instances.size() / PropScatter.FLOATS_PER_INSTANCE:
			var data: PackedFloat32Array = scatter.instances.slice(i * 5, i * 5 + 5)
			if mesh.get_aabb().end.y * data[4] < MIN_HEIGHT or not area.has_point(Vector2(data[0], data[2])):
				continue
			if index < 0:
				index = shapes.size()
				shapes.append(_shape_of(mesh, Transform3D.IDENTITY))
			data.append(index)
			obstacles.append_array(data)
	for node: Node in map.find_children("*", "MeshInstance3D", true, false):
		var building: MeshInstance3D = node as MeshInstance3D
		var box: AABB = building.global_transform * building.get_aabb()
		if building.mesh == null or box.size.x > GROUND_MESH_SIZE or box.size.y < MIN_HEIGHT:
			continue
		if not area.intersects(Rect2(box.position.x, box.position.z, box.size.x, box.size.z)):
			continue
		# Turned and scaled already, seen from the middle of its base.
		var base: Vector3 = Vector3(box.get_center().x, box.position.y, box.get_center().z).snappedf(0.1)
		shapes.append(_shape_of(building.mesh, building.global_transform.translated(-base)))
		obstacles.append_array(PackedFloat32Array([base.x, base.y, base.z, 0.0, 1.0, shapes.size() - 1]))


## Walks over all triangles in steps smaller than a cell and keeps the lowest and highest height per cell.
func _shape_of(mesh: Mesh, place: Transform3D) -> ObstacleShapeDef:
	var box: AABB = place * mesh.get_aabb()
	var shape: ObstacleShapeDef = ObstacleShapeDef.new()
	# Small models (1 m trees) are scaled by their instances.
	var unit: float = minf(MIN_CELL, maxf(box.size.x, box.size.z) / 8.0)
	shape.cell_size = snappedf(maxf(unit, maxf(box.size.x, box.size.z) / MAX_CELLS), 0.001)
	shape.origin = Vector2(box.position.x, box.position.z).snappedf(0.001)
	shape.columns = floori(box.size.x / shape.cell_size) + 1
	var cells: int = shape.columns * (floori(box.size.z / shape.cell_size) + 1)
	shape.low.resize(cells)
	shape.high.resize(cells)
	shape.low.fill(INF)
	shape.high.fill(-INF)
	# Whether the lowest surface of the cell faces up.
	var open_top: PackedByteArray = PackedByteArray()
	open_top.resize(cells)
	var faces: PackedVector3Array = mesh.get_faces()
	for i: int in range(0, faces.size(), 3):
		var a: Vector3 = place * faces[i]
		var ab: Vector3 = place * faces[i + 1] - a
		var ac: Vector3 = place * faces[i + 2] - a
		# Front faces are clockwise.
		var up: float = ac.cross(ab).normalized().y
		var steps: int = clampi(ceili(maxf(ab.length(), ac.length()) / (shape.cell_size * 0.5)), 1, 200)
		for u: int in steps + 1:
			for v: int in steps + 1 - u:
				var p: Vector3 = a + ab * (float(u) / steps) + ac * (float(v) / steps)
				var column: int = clampi(floori((p.x - shape.origin.x) / shape.cell_size), 0, shape.columns - 1)
				var row: int = maxi(floori((p.z - shape.origin.y) / shape.cell_size), 0)
				var at: int = mini(row * shape.columns + column, cells - 1)
				if p.y < shape.low[at] - 0.01:
					open_top[at] = 1 if up > FACES_UP else 0
				shape.low[at] = minf(shape.low[at], p.y)
				shape.high[at] = maxf(shape.high[at], p.y)
				shape.reach = maxf(shape.reach, Vector2(p.x, p.z).length())
	for at: int in cells:
		if shape.high[at] == -INF:
			shape.low[at] = 0.0
			shape.high[at] = -1.0
			continue
		if open_top[at] == 1:
			shape.low[at] = minf(shape.low[at], box.position.y)
		shape.low[at] = snappedf(shape.low[at], 0.01)
		shape.high[at] = maxf(snappedf(shape.high[at], 0.01), shape.low[at])
	shape.top = snappedf(box.end.y, 0.01)
	shape.reach = snappedf(shape.reach + 0.05, 0.1)
	return shape


# --- Text ----------------------------------------------------------------------------------------------------


func _numbers(values: PackedFloat32Array, step: float) -> String:
	var out: PackedStringArray = PackedStringArray()
	for value: float in values:
		out.append(String.num(snappedf(value, step), 3))
	return "PackedFloat32Array(%s)" % ", ".join(out)


func _vector(value: Vector2) -> String:
	return "Vector2(%s, %s)" % [String.num(value.x, 3), String.num(value.y, 3)]


func _grid_body(grid: TerrainFloorDef) -> String:
	return (
		"origin = %s\ncell_size = %s\ncolumns = %d\nheights = %s\n"
		% [_vector(grid.origin), String.num(grid.cell_size, 3), grid.columns, _numbers(grid.heights, 0.1)]
	)


func _grid_text(grid: TerrainFloorDef) -> String:
	var out: String = '[gd_resource type="Resource" script_class="TerrainFloorDef" load_steps=2 format=3]\n\n'
	out += '[ext_resource type="Script" path="res://src/data/terrain_floor_def.gd" id="1_floor"]\n\n'
	return out + '[resource]\nscript = ExtResource("1_floor")\n' + _grid_body(grid)


func _map_text(
	ground_path: String,
	given: TerrainFloorDef,
	floor_grid: TerrainFloorDef,
	shapes: Array[ObstacleShapeDef],
	obstacles: PackedFloat32Array
) -> String:
	var own_floor: bool = floor_grid != given
	var out: String = '[gd_resource type="Resource" script_class="CollisionMapDef" format=3]\n\n'
	out += '[ext_resource type="Script" path="res://src/data/collision_map_def.gd" id="1_map"]\n'
	out += '[ext_resource type="Script" path="res://src/data/obstacle_shape_def.gd" id="2_shape"]\n'
	out += '[ext_resource type="Script" path="res://src/data/terrain_floor_def.gd" id="3_grid"]\n'
	out += '[ext_resource type="Resource" path="%s" id="4_ground"]\n' % ground_path
	if own_floor:
		out += '\n[sub_resource type="Resource" id="floor"]\nscript = ExtResource("3_grid")\n' + _grid_body(floor_grid)
	else:
		out += '[ext_resource type="Resource" path="%s" id="5_floor"]\n' % given.resource_path
	var names: PackedStringArray = PackedStringArray()
	for i: int in shapes.size():
		var shape: ObstacleShapeDef = shapes[i]
		names.append('SubResource("shape_%d")' % i)
		out += '\n[sub_resource type="Resource" id="shape_%d"]\nscript = ExtResource("2_shape")\n' % i
		out += "origin = %s\ncell_size = %s\n" % [_vector(shape.origin), String.num(shape.cell_size, 3)]
		out += "columns = %d\nlow = %s\n" % [shape.columns, _numbers(shape.low, 0.01)]
		out += "high = %s\ntop = %s\n" % [_numbers(shape.high, 0.01), String.num(shape.top, 3)]
		out += "reach = %s\n" % String.num(shape.reach, 3)
	out += '\n[resource]\nscript = ExtResource("1_map")\nground = ExtResource("4_ground")\n'
	out += "flight_floor = %s\n" % ('SubResource("floor")' if own_floor else 'ExtResource("5_floor")')
	out += 'shapes = Array[ExtResource("2_shape")]([%s])\n' % ", ".join(names)
	return out + "obstacles = %s\n" % _numbers(obstacles, 0.01)
