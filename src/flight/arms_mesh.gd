# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Builds the meshes of the arms on an airframe (M8-53) from its `ArmsLayoutDef`: pylons and gun barrels in one mesh,
## a turret, and the bomb bay doors at three stages of opening. All use the palette material (gun metal and steel),
## so every mesh is one draw call. Meshes are built once per airframe and choice of weapons and then shared.
class_name ArmsMesh
extends RefCounted

const PALETTE_MATERIAL: String = "res://assets/palette/pal_neu_material.tres"
## Columns of the palette (docs/assets/11-art-bible.md §2) and its grid.
const STEEL: int = 6
const GUN_METAL: int = 7
const GLASS: int = 21
const BLACK: int = 22
const PALETTE_GRID: float = 16.0
const SIDES: int = 10
## A pylon reaches this far into the skin, so that no gap shows on a curved wing.
const EMBED: float = 0.08
## Fore and aft size of a pylon, and its thickness.
const PYLON: Vector3 = Vector3(0.09, 0.0, 0.85)
const RAIL: Vector3 = Vector3(0.1, 0.05, 1.25)
## Half the distance between the barrels of a turret as a share of its radius, and their length.
const TWIN_GAP: float = 0.3
const TURRET_BARREL: float = 1.9
## Angles of the bay doors at the stages 0 (closed), 1 and 2 (open).
const DOOR_ANGLES: Array[float] = [0.0, 45.0, 95.0]
## Outline of a gun blister: [share of the barrel length behind the muzzle, radius in barrel radii].
const BLISTER: Array[Array] = [[0.3, 1.1], [0.36, 1.7], [0.55, 2.5], [0.9, 2.9], [1.4, 2.3], [1.9, 0.0]]
const DOOR_THICKNESS: float = 0.03

static var _cache: Dictionary[String, ArrayMesh] = {}

var _points: PackedVector3Array = PackedVector3Array()
var _normals: PackedVector3Array = PackedVector3Array()
var _uvs: PackedVector2Array = PackedVector2Array()


## Pylons for `stores` stores and `barrels` barrels of the fixed gun; null when the airframe has neither.
static func fixed_arms(layout: ArmsLayoutDef, stores: int, barrels: int) -> ArrayMesh:
	var key: String = "%s/arms/%d/%d" % [layout.id, stores, barrels]
	if not _cache.has(key):
		var builder: ArmsMesh = ArmsMesh.new()
		for point: Vector3 in layout.store_points(stores):
			builder._pylon(point, layout.pylon_height)
		for i: int in mini(barrels, layout.muzzles.size()):
			builder._barrel(layout.muzzles[i], layout.barrel_length, layout.barrel_radius)
			builder._barrel_mount(layout, i)
		_cache[key] = builder._mesh()
	return _cache[key]


## Turret with `barrels` barrels that point to -Z; its origin is the point on the skin it turns around.
static func turret(layout: ArmsLayoutDef, index: int, barrels: int) -> ArrayMesh:
	var mount: ArmsLayoutDef.Mount = layout.turret_mounts[index] as ArmsLayoutDef.Mount
	var key: String = "%s/turret/%d/%d" % [layout.id, mount, barrels]
	if not _cache.has(key):
		var builder: ArmsMesh = ArmsMesh.new()
		var r: float = layout.turret_radius
		var down: float = -1.0 if mount == ArmsLayoutDef.Mount.VENTRAL else 1.0
		var height: float = r * 0.42 * down
		if mount == ArmsLayoutDef.Mount.TAIL:
			r *= 0.55
			height = 0.0
			builder._lathe(Vector3.ZERO, Vector3.UP, [[-r, 0.0], [-r * 0.7, r * 0.7], [0.0, r]], GLASS)
			builder._lathe(Vector3.ZERO, Vector3.UP, [[0.0, r], [r * 0.7, r * 0.7], [r, 0.0]], GLASS)
		else:
			var axis: Vector3 = Vector3.UP * down
			builder._lathe(
				Vector3.ZERO, axis, [[-0.25 * r, r * 1.1], [0.16 * r, r * 1.1], [0.18 * r, r * 0.95]], GUN_METAL
			)
			builder._lathe(Vector3.ZERO, axis, [[0.16 * r, r * 0.95], [0.4 * r, r * 0.88], [0.66 * r, r * 0.62]], GLASS)
			builder._lathe(Vector3.ZERO, axis, [[0.66 * r, r * 0.62], [0.78 * r, r * 0.3], [0.8 * r, 0.0]], GUN_METAL)
		for i: int in barrels:
			var side: float = (float(i) - float(barrels - 1) * 0.5) * 2.0 * TWIN_GAP * layout.turret_radius
			var reach: float = layout.turret_radius * TURRET_BARREL
			builder._barrel(Vector3(side, height, -reach), reach, layout.barrel_radius)
		_cache[key] = builder._mesh()
	return _cache[key]


## Bomb bay doors at `stage` (index of DOOR_ANGLES); its points are in the space of the model.
static func bay(layout: ArmsLayoutDef, stage: int) -> ArrayMesh:
	var key: String = "%s/bay/%d" % [layout.id, stage]
	if not _cache.has(key):
		var builder: ArmsMesh = ArmsMesh.new()
		builder._bay(layout, deg_to_rad(DOOR_ANGLES[stage]))
		_cache[key] = builder._mesh()
	return _cache[key]


## Position of a barrel's mouth on a turret, in the space of the turret.
static func turret_muzzle(layout: ArmsLayoutDef) -> Vector3:
	return Vector3(0.0, 0.0, -layout.turret_radius * TURRET_BARREL)


func _pylon(skin: Vector3, height: float) -> void:
	var top: float = skin.y + EMBED
	var bottom: float = skin.y - height
	# Six-cornered blade: pointed at the leading and trailing edge, shorter at the store.
	var rings: Array[PackedVector3Array] = []
	for level: Array in [[top, 1.0], [bottom, 0.78]]:
		var y: float = level[0]
		var share: float = level[1]
		var half: float = PYLON.z * 0.5 * share
		var w: float = PYLON.x * 0.5
		var middle: float = skin.z + PYLON.z * 0.04
		(
			rings
			. append(
				PackedVector3Array(
					[
						Vector3(skin.x, y, middle - half),
						Vector3(skin.x + w, y, middle - half * 0.55),
						Vector3(skin.x + w, y, middle + half * 0.5),
						Vector3(skin.x, y, middle + half),
						Vector3(skin.x - w, y, middle + half * 0.5),
						Vector3(skin.x - w, y, middle - half * 0.55),
					]
				)
			)
		)
	for i: int in 6:
		var j: int = (i + 1) % 6
		_quad(rings[0][i], rings[0][j], rings[1][j], rings[1][i], STEEL, Vector3(skin.x, bottom, skin.z))
	_box(Vector3(skin.x, bottom - RAIL.y * 0.1, skin.z), RAIL, GUN_METAL)


## Barrel with a cooling jacket and a flared muzzle; `muzzle` is its front end.
func _barrel(muzzle: Vector3, length: float, radius: float) -> void:
	var r: float = radius
	_lathe(
		muzzle,
		Vector3.BACK,
		[
			[0.0, r * 0.45],
			[0.0, r * 1.15],
			[length * 0.09, r * 1.15],
			[length * 0.13, r * 0.75],
			[length * 0.3, r * 0.75]
		],
		GUN_METAL
	)
	_lathe(muzzle, Vector3.BACK, [[length * 0.3, r * 0.75], [length * 0.32, r * 1.05], [length, r * 1.1]], GUN_METAL)
	# The dark mouth.
	_lathe(muzzle, Vector3.BACK, [[0.02, 0.0], [0.01, r * 0.5]], BLACK)


## The part around a barrel where it leaves the skin (`ArmsLayoutDef.Barrel`).
func _barrel_mount(layout: ArmsLayoutDef, index: int) -> void:
	var muzzle: Vector3 = layout.muzzles[index]
	var r: float = layout.barrel_radius
	var length: float = layout.barrel_length
	match layout.barrel_mounts[index]:
		ArmsLayoutDef.Barrel.BLISTER:
			var profile: Array[Array] = []
			for step: Array in BLISTER:
				var along: float = step[0]
				var width: float = step[1]
				profile.append([length * along, r * width])
			_lathe(muzzle, Vector3.BACK, profile, STEEL)
		ArmsLayoutDef.Barrel.BALL:
			var ball: float = r * 3.2
			var at: Vector3 = muzzle + Vector3.BACK * length * 0.6
			_lathe(at, Vector3.BACK, [[-ball, 0.0], [-ball * 0.7, ball * 0.7], [0.0, ball], [ball, ball]], GUN_METAL)


func _bay(layout: ArmsLayoutDef, angle: float) -> void:
	var half: float = layout.bay_width * 0.5
	var front: Vector3 = layout.bay_front + Vector3.DOWN * 0.02
	var rear: Vector3 = layout.bay_rear + Vector3.DOWN * 0.02
	# The belly curves up towards the sides; the doors lie flat under it.
	for side: float in [-1.0, 1.0]:
		var hinge: Vector3 = Vector3(side * half, 0.0, 0.0)
		var leaf: Vector3 = Vector3(-side * cos(angle), -sin(angle), 0.0) * (half - 0.02)
		var across: Vector3 = Vector3(-side * sin(angle), cos(angle), 0.0) * DOOR_THICKNESS
		if side > 0.0:
			across = Vector3(-sin(angle), cos(angle), 0.0) * DOOR_THICKNESS
		var a: Vector3 = front + hinge
		var b: Vector3 = rear + hinge
		var middle: Vector3 = (a + b + leaf) * 0.5
		for face: Vector3 in [Vector3.ZERO, -across]:
			var outward: Vector3 = middle + (across if face == Vector3.ZERO else -across * 2.0)
			_quad(a + face, b + face, b + leaf + face, a + leaf + face, STEEL, middle * 2.0 - outward)
		_quad(a + leaf, b + leaf, b + leaf - across, a + leaf - across, GUN_METAL, middle)
		_quad(a, a + leaf, a + leaf - across, a - across, GUN_METAL, middle)
		_quad(b, b + leaf, b + leaf - across, b - across, GUN_METAL, middle)
	var rim: Vector3 = Vector3(half, 0.0, 0.0)
	var up: Vector3 = Vector3.UP * 0.012
	_quad(
		front - rim + up, front + rim + up, rear + rim + up, rear - rim + up, BLACK, (front + rear) * 0.5 + Vector3.UP
	)


func _box(middle: Vector3, size: Vector3, colour: int) -> void:
	var h: Vector3 = size * 0.5
	for axis: int in 3:
		for side: float in [-1.0, 1.0]:
			var n: Vector3 = Vector3.ZERO
			n[axis] = side * h[axis]
			var u: Vector3 = Vector3.ZERO
			u[(axis + 1) % 3] = h[(axis + 1) % 3]
			var v: Vector3 = Vector3.ZERO
			v[(axis + 2) % 3] = h[(axis + 2) % 3]
			_quad(middle + n - u - v, middle + n + u - v, middle + n + u + v, middle + n - u + v, colour, middle)


## Flat four-sided face that looks away from `inside`.
func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, colour: int, inside: Vector3) -> void:
	var normal: Vector3 = (c - a).cross(b - a).normalized()
	var corners: PackedVector3Array = PackedVector3Array([a, b, c, a, c, d])
	if normal.dot((a + c) * 0.5 - inside) < 0.0:
		normal = -normal
		corners = PackedVector3Array([a, c, b, a, d, c])
	for corner: Vector3 in corners:
		_vertex(corner, normal, colour)


## Smooth surface of revolution around `axis` through `origin`; `profile` = [distance along the axis, radius].
func _lathe(origin: Vector3, axis: Vector3, profile: Array[Array], colour: int) -> void:
	var u: Vector3 = axis.cross(Vector3.RIGHT if absf(axis.x) < 0.9 else Vector3.UP).normalized()
	var v: Vector3 = axis.cross(u)
	for i: int in profile.size() - 1:
		var h0: float = profile[i][0]
		var r0: float = profile[i][1]
		var h1: float = profile[i + 1][0]
		var r1: float = profile[i + 1][1]
		for k: int in SIDES:
			var out0: Vector3 = u * cos(TAU * k / SIDES) + v * sin(TAU * k / SIDES)
			var out1: Vector3 = u * cos(TAU * (k + 1) / SIDES) + v * sin(TAU * (k + 1) / SIDES)
			var n0: Vector3 = (out0 * (h1 - h0) - axis * (r1 - r0)).normalized()
			var n1: Vector3 = (out1 * (h1 - h0) - axis * (r1 - r0)).normalized()
			var a: Vector3 = origin + axis * h0 + out0 * r0
			var b: Vector3 = origin + axis * h1 + out0 * r1
			var c: Vector3 = origin + axis * h1 + out1 * r1
			var d: Vector3 = origin + axis * h0 + out1 * r0
			var clockwise: bool = (c - a).cross(b - a).dot(n0) + (d - a).cross(c - a).dot(n0) >= 0.0
			var order: Array[Array] = [[a, n0], [b, n0], [c, n1], [a, n0], [c, n1], [d, n1]]
			if not clockwise:
				order = [[a, n0], [c, n1], [b, n0], [a, n0], [d, n1], [c, n1]]
			for corner: Array in order:
				var at: Vector3 = corner[0]
				var normal: Vector3 = corner[1]
				_vertex(at, normal, colour)


func _vertex(at: Vector3, normal: Vector3, colour: int) -> void:
	_points.append(at)
	_normals.append(normal)
	_uvs.append(Vector2(fmod(colour, PALETTE_GRID) + 0.5, floorf(colour / PALETTE_GRID) + 0.5) / PALETTE_GRID)


func _mesh() -> ArrayMesh:
	if _points.is_empty():
		return null
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, load(PALETTE_MATERIAL) as Material)
	return mesh
