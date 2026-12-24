# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Draws every effect, projectile, trail, wreck and parked unit of a mission once while the loading
## screen is still on display, so their shaders are compiled then and not at the first shots (QA F1).
##
## Without it the first fight after an install froze for about 1 s (Vulkan and OpenGL): a shader is
## compiled when something using it is drawn for the first time. For each distinct mesh, material and
## particle setup below the given nodes this node puts one microscopic proxy in front of the camera
## and frees itself after `FRAMES` frames. The originals are not touched: no pool slot, budget,
## counter or random stream is used.
class_name RenderWarmup
extends Node3D

## Frames drawn; trails need several to get their first points.
const FRAMES: int = 8
## Metres in front of the camera, and the size factor that makes the proxies invisible there.
const DISTANCE: float = 20.0
const PROXY_SCALE: float = 0.0005

var _overrides: Array[Material] = []
var _seen: Dictionary[String, bool] = {}
var _frames_left: int = FRAMES


## Warms up everything drawn below `roots` (nodes outside the tree are allowed) in view of `camera`.
## `overrides` are materials that meshes get later as `material_override`, e.g. battle damage.
static func start(camera: Camera3D, roots: Array[Node], overrides: Array[Material] = []) -> RenderWarmup:
	var warmup: RenderWarmup = RenderWarmup.new()
	warmup.name = "RenderWarmup"
	warmup._overrides = overrides
	for root: Node in roots:
		warmup._add_below(root)
	camera.add_child(warmup)
	warmup.position = Vector3.FORWARD * DISTANCE
	return warmup


## Warms up a flight scene: everything in it except the map and the camera, `parked` units that are
## outside the tree, and the battle-damage material.
static func start_for(sandbox: FlightSandbox, parked: Array[Node] = []) -> RenderWarmup:
	var roots: Array[Node] = parked.duplicate()
	for child: Node in sandbox.get_children():
		if child != sandbox.map and child != sandbox.camera_rig:
			roots.append(child)
	return start(sandbox.camera_rig.camera, roots, [AircraftVisual.damaged_material()])


func _process(_delta: float) -> void:
	_frames_left -= 1
	if _frames_left < 0:
		queue_free()


func _add_below(node: Node) -> void:
	if node is GeometryInstance3D:
		_add_proxy(node as GeometryInstance3D)
	for child: Node in node.get_children():
		_add_below(child)


func _add_proxy(source: GeometryInstance3D) -> void:
	var proxy: GeometryInstance3D = null
	var parts: Array[Object] = [source.material_override, source.material_overlay]
	if source is GPUParticles3D and (source as GPUParticles3D).draw_pass_1 is QuadMesh:
		proxy = _particles(source as GPUParticles3D, parts)
	elif source is MultiMeshInstance3D:
		proxy = _multimesh(source as MultiMeshInstance3D, parts)
	elif source is MeshInstance3D:
		proxy = _mesh(source as MeshInstance3D, parts)
	elif source is Trail3D:
		proxy = _trail(source as Trail3D)
	if proxy == null:
		return
	var key: String = "%s:%d" % [source.get_class(), source.cast_shadow]
	for part: Object in parts:
		key += ":%d" % (part.get_instance_id() if part != null else 0)
	if _seen.has(key):
		proxy.free()
		return
	_seen[key] = true
	proxy.material_override = source.material_override
	proxy.material_overlay = source.material_overlay
	proxy.cast_shadow = source.cast_shadow
	proxy.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(proxy)
	if proxy is MeshInstance3D:
		_add_overrides(proxy as MeshInstance3D)


## One more proxy per override material and vertex format (a shader pipeline depends on both).
func _add_overrides(proxy: MeshInstance3D) -> void:
	var mesh: ArrayMesh = proxy.mesh as ArrayMesh
	if mesh == null or mesh.get_surface_count() == 0:
		return
	for material: Material in _overrides:
		var key: String = "override:%d:%d" % [material.get_instance_id(), mesh.surface_get_format(0)]
		if _seen.has(key):
			continue
		_seen[key] = true
		var copy: MeshInstance3D = proxy.duplicate() as MeshInstance3D
		copy.material_override = material
		add_child(copy)


static func _particles(source: GPUParticles3D, parts: Array[Object]) -> GeometryInstance3D:
	parts.append(source.process_material)
	parts.append(source.draw_pass_1)
	var proxy: GPUParticles3D = GPUParticles3D.new()
	proxy.amount = 1
	proxy.explosiveness = 1.0
	proxy.lifetime = source.lifetime
	proxy.local_coords = source.local_coords
	proxy.process_material = source.process_material
	proxy.draw_pass_1 = _shrunk(source.draw_pass_1)
	proxy.visibility_aabb = AABB(Vector3.ONE * -1.0e5, Vector3.ONE * 2.0e5)
	proxy.scale = Vector3.ONE * PROXY_SCALE
	return proxy


static func _multimesh(source: MultiMeshInstance3D, parts: Array[Object]) -> GeometryInstance3D:
	if source.multimesh == null or source.multimesh.mesh == null:
		return null
	parts.append(source.multimesh.mesh)
	var copy: MultiMesh = MultiMesh.new()
	copy.transform_format = source.multimesh.transform_format
	copy.use_colors = source.multimesh.use_colors
	copy.use_custom_data = source.multimesh.use_custom_data
	copy.mesh = source.multimesh.mesh
	copy.instance_count = 1
	copy.set_instance_transform(0, Transform3D.IDENTITY)
	var proxy: MultiMeshInstance3D = MultiMeshInstance3D.new()
	proxy.multimesh = copy
	proxy.scale = Vector3.ONE * PROXY_SCALE
	return proxy


static func _mesh(source: MeshInstance3D, parts: Array[Object]) -> GeometryInstance3D:
	if source.mesh == null:
		return null
	parts.append(source.mesh)
	var proxy: MeshInstance3D = MeshInstance3D.new()
	proxy.mesh = _shrunk(source.mesh)
	for i: int in source.get_surface_override_material_count():
		parts.append(source.get_surface_override_material(i))
		proxy.set_surface_override_material(i, source.get_surface_override_material(i))
	proxy.scale = Vector3.ONE * PROXY_SCALE
	return proxy


## Particles ignore the scale of their emitter and billboards (muzzle flash) that of their node, so
## a quad itself has to be microscopic: at full size the proxies showed as a white flash.
static func _shrunk(mesh: Mesh) -> Mesh:
	if not mesh is QuadMesh:
		return mesh
	var quad: QuadMesh = mesh.duplicate() as QuadMesh
	quad.size *= PROXY_SCALE
	return quad


## All trails share one built-in material, so one proxy is enough. It draws itself behind the moving camera rig.
static func _trail(source: Trail3D) -> GeometryInstance3D:
	var proxy: Trail3D = source.duplicate() as Trail3D
	proxy.width = PROXY_SCALE
	proxy.emitting = true
	return proxy
