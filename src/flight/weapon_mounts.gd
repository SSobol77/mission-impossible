# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
class_name WeaponMounts
extends RefCounted
## The arms that show on an aircraft (M4-12, M8-53, art bible §7), built from the same definition that the flight uses,
## so the picture and the fight agree:
## - every missile hangs on a pylon of its own, and firing one takes one away (outermost first);
## - bombs of an aircraft with a bay are inside; the doors open when one falls;
## - the fixed gun has as many barrels as `WeaponDef.barrels`, and each `TurretDef` is a turret that turns to
##   its target.
##
## The hangar and `Aircraft` both use it. Places come from `ArmsLayoutDef` of the shown airframe. Nothing is drawn
## beyond `draw_distance` (the switch to LOD1). Presentation only: no gameplay state.

const NODE_NAME: StringName = &"WeaponMounts"
const ARMS_NAME: StringName = &"Arms"
const WEAPON_PATH: String = "res://content/weapons/%s.tres"
## The munition models are oversized to be read in flight (art bible §7); on the pylons they are nearer to life.
const STORE_SCALE: float = 0.8
const TURRET_TURN_DEG_S: float = 260.0
## Seconds the bay stays open after a bomb, and the time of one stage of the doors.
const BAY_OPEN_S: float = 1.6
const BAY_STAGE_S: float = 0.09

## All arms except the airframe itself; null when an aircraft has none.
var root: Node3D
## The stores under the wings; null without any.
var instance: MultiMeshInstance3D
## Stores that hang outside at full ammo.
var slots: int = 0
var layout: ArmsLayoutDef
var turrets: Array[Node3D] = []

var _facings: PackedFloat32Array = PackedFloat32Array()
var _bay: MeshInstance3D
var _bay_open_s: float = 0.0
var _bay_stage: float = 0.0
var _barrels: int = 0


## Builds (or rebuilds) the arms of `definition` under `model`, whose airframe has the layout `p_layout`.
func build(model: Node3D, definition: AircraftDef, p_layout: ArmsLayoutDef, draw_distance: float = 0.0) -> void:
	clear(model)
	layout = p_layout
	if layout == null:
		return
	root = Node3D.new()
	root.name = ARMS_NAME
	var gun: WeaponDef = weapon(definition.primary_weapon_id)
	_barrels = mini(gun.barrels, layout.muzzles.size()) if gun != null else 0
	var stores: WeaponDef = weapon(definition.secondary_weapon_id)
	if stores != null and not layout.internal_bay:
		slots = mini(definition.secondary_ammo, layout.capacity())
		_hang(stores.store_model(definition.team), draw_distance)
	_add_part(ArmsMesh.fixed_arms(layout, slots, _barrels), draw_distance)
	if layout.internal_bay and stores != null and definition.secondary_ammo > 0:
		_bay = _add_part(ArmsMesh.bay(layout, 0), draw_distance)
	for i: int in mini(definition.turrets.size(), layout.turret_points.size()):
		var turret_gun: WeaponDef = weapon(definition.turrets[i].weapon_id)
		if turret_gun == null:
			continue
		var turret: MeshInstance3D = _add_part(ArmsMesh.turret(layout, i, turret_gun.barrels), draw_distance)
		turret.position = layout.turret_points[i]
		turret.rotation.y = -deg_to_rad(definition.turrets[i].facing_deg)
		_facings.append(turret.rotation.y)
		turrets.append(turret)
	model.add_child(root)


## Shows `remaining` stores (capped at the slots); the outermost go first. The pylons stay.
func set_remaining(remaining: int) -> void:
	if instance == null:
		return
	instance.multimesh.visible_instance_count = clampi(remaining, 0, slots)
	instance.visible = remaining > 0


## Stores drawn under the wings.
func visible_count() -> int:
	if instance == null or not instance.visible:
		return 0
	return instance.multimesh.visible_instance_count


## Barrels of the fixed gun that the model shows.
func barrel_count() -> int:
	return _barrels


## Muzzle of round number `shot` of the fixed gun in the space of the model: the barrels fire in turn.
func muzzle_of(shot: int) -> Vector3:
	return layout.muzzles[posmod(shot, _barrels)] if _barrels > 0 else Vector3.ZERO


## Muzzle of turret `index` in the space of the model, as it stands now.
func turret_muzzle(index: int) -> Vector3:
	return turrets[index].transform * ArmsMesh.turret_muzzle(layout) if index < turrets.size() else Vector3.ZERO


## Opens the bomb bay for a moment (a bomb has been released).
func open_bay() -> void:
	_bay_open_s = BAY_OPEN_S


func bay_is_open() -> bool:
	return _bay_open_s > 0.0


## Turns turret `index` towards the yaw `wanted` (radians in the space of the model, 0 = ahead); `INF` = rest position.
func aim_turret(index: int, wanted: float, delta: float) -> void:
	if index >= turrets.size():
		return
	var target: float = _facings[index] if is_inf(wanted) else wanted
	var turret: Node3D = turrets[index]
	turret.rotation.y = rotate_toward(turret.rotation.y, target, deg_to_rad(TURRET_TURN_DEG_S) * delta)


## Moves the bay doors.
func update(delta: float) -> void:
	if _bay == null:
		return
	_bay_open_s = maxf(_bay_open_s - delta, 0.0)
	var last: float = float(ArmsMesh.DOOR_ANGLES.size() - 1)
	var before: int = roundi(_bay_stage)
	_bay_stage = move_toward(_bay_stage, last if _bay_open_s > 0.0 else 0.0, delta / BAY_STAGE_S)
	if roundi(_bay_stage) != before:
		_bay.mesh = ArmsMesh.bay(layout, roundi(_bay_stage))


func clear(model: Node3D) -> void:
	var old: Node = model.get_node_or_null(NodePath(ARMS_NAME))
	if old != null:
		model.remove_child(old)
		old.queue_free()
	root = null
	instance = null
	slots = 0
	turrets.clear()
	_facings.clear()
	_bay = null
	_bay_stage = 0.0
	_bay_open_s = 0.0
	_barrels = 0


static func weapon(weapon_id: StringName) -> WeaponDef:
	if weapon_id == &"":
		return null
	var path: String = WEAPON_PATH % weapon_id
	return load(path) as WeaponDef if ResourceLoader.exists(path) else null


func _hang(scene: PackedScene, draw_distance: float) -> void:
	var mesh: Mesh = WeaponModels.mesh_of(scene)
	if mesh == null or slots == 0:
		slots = 0
		return
	var points: Array[Vector3] = layout.store_points(slots)
	var multimesh: MultiMesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = points.size()
	for i: int in points.size():
		var at: Vector3 = points[i] + Vector3.DOWN * layout.pylon_height
		multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * STORE_SCALE), at))
	instance = MultiMeshInstance3D.new()
	instance.name = NODE_NAME
	instance.multimesh = multimesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.visibility_range_end = maxf(draw_distance, 0.0)
	root.add_child(instance)
	set_remaining(slots)


func _add_part(mesh: Mesh, draw_distance: float) -> MeshInstance3D:
	if mesh == null:
		return null
	var part: MeshInstance3D = MeshInstance3D.new()
	part.mesh = mesh
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.visibility_range_end = maxf(draw_distance, 0.0)
	root.add_child(part)
	return part


## Bounds of every mesh under `model`, in the model's local space.
static func model_bounds(model: Node3D) -> AABB:
	var bounds: AABB = AABB()
	var first: bool = true
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_node: MeshInstance3D = node as MeshInstance3D
		if mesh_node.mesh == null:
			continue
		var box: AABB = _relative(model, mesh_node) * mesh_node.get_aabb()
		bounds = box if first else bounds.merge(box)
		first = false
	return bounds


static func _relative(model: Node3D, mesh_node: MeshInstance3D) -> Transform3D:
	var xform: Transform3D = Transform3D()
	var node: Node = mesh_node
	while node != null and node != model:
		if node is Node3D:
			xform = (node as Node3D).transform * xform
		node = node.get_parent()
	return xform
