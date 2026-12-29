# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Presentation of a GroundBattle (M4-04): MultiMesh layers per side and unit type of its waves
## (M8-59: a wave can mix heavy tanks and armoured carriers), positions interpolated between battle
## ticks, units beyond `GroundBattleDef.draw_distance_m` from the active camera culled (LOD).
##
## A type with several models (M8-65) has one layer per model: the units take turns by their slot number. Types with
## `far_models` have a second, lighter layer from `FAR_M` on. An empty layer costs no draw call. Every model is baked
## into one mesh; units without a model fall back to a box hull. Units stand on the ground (`GroundBattle.slot_pose`).
## Reads the battle only through its query methods; never mutates it (`_process` is presentation).
##
## A knocked-out vehicle stays where it fell (M8-69): the same model in soot, thrown off the lane so that the next
## column can pass, up to `WRECKS_MAX` of them. What sinks into water leaves nothing.
class_name GroundBattleView
extends Node3D

## A vehicle was knocked out; `stays` = its wreck stands at `at`.
signal vehicle_wrecked(at: Vector3, stays: bool)
## The oldest wreck made room for a new one.
signal wreck_removed

## Hull size (x = width, y = height, z = length) per kind.
const HULL_SIZE: Dictionary[GroundUnitDef.Kind, Vector3] = {
	GroundUnitDef.Kind.TANK: Vector3(3.4, 1.8, 5.6),
	GroundUnitDef.Kind.TRUCK: Vector3(2.4, 2.4, 6.0),
}

## Distance from the camera (m) from which the lighter models are drawn.
const FAR_M: float = 220.0
## The same in the slim version (M8-82).
const SLIM_FAR_M: float = 60.0
const LOOKS_MAX: int = 16
const WRECKS_MAX: int = 18
## Metres from the middle of the lane to a wreck, and how far it is turned out of its direction (radians).
const WRECK_ASIDE_M: float = 6.5
const WRECK_TURN: float = 0.6
const TYPES_MAX: int = 64


class Layer:
	extends RefCounted
	var node: MultiMeshInstance3D
	## Height of the instance origin above the unit's ground position (box hulls are centred).
	var lift: float = 0.0
	var count: int = 0
	## The burnt vehicles of the same model; made with the layer, so that nothing is created in combat.
	var wrecks: MultiMeshInstance3D
	var wreck_count: int = 0


class Wreck:
	extends RefCounted
	var def: GroundUnitDef
	var team: Team.Faction
	var look: int
	var stand: Transform3D


var far_m: float = SLIM_FAR_M if SlimBuild.is_active() else FAR_M
var battle: GroundBattle
## Units drawn in the last frame (all layers).
var drawn_count: int = 0
## The ground of the map; null = wrecks keep the height of the lane.
var surface: GroundSurface

var _layers: Dictionary[int, Layer] = {}
## Unit types of each side in the order of its wave; the place in the list is part of the layer key.
var _types: Dictionary[Team.Faction, Array] = {}
var _wrecks: Array[Wreck] = []
var _wrecks_total: int = 0


## Builds the MultiMesh layers for `p_battle` (call after `GroundBattle.setup`).
func bind(p_battle: GroundBattle) -> void:
	if battle != null and battle.unit_destroyed.is_connected(_on_unit_destroyed):
		battle.unit_destroyed.disconnect(_on_unit_destroyed)
	battle = p_battle
	battle.unit_destroyed.connect(_on_unit_destroyed)
	_wrecks.clear()
	for child: Node in get_children():
		# Detach now so the new layers get their plain names (re-binding to another battle).
		remove_child(child)
		child.queue_free()
	_layers.clear()
	_types.clear()
	for team: Team.Faction in [Team.Faction.BLUE, Team.Faction.RED]:
		_types[team] = []
		for def: GroundUnitDef in battle.definition.wave_for(team):
			if def == null or _types[team].has(def):
				continue
			_types[team].append(def)
			var title: String = _layer_name(team, def)
			for look: int in def.look_count():
				var suffix: String = "" if look == 0 else "_%d" % (look + 1)
				_add_layer(_layer_key(team, def, look, false), title + suffix, def, def.model_of(look))
				if not def.far_models.is_empty():
					_add_layer(_layer_key(team, def, look, true), title + suffix + "_Far", def, def.far_models[look])


func _add_layer(key: int, title: String, def: GroundUnitDef, model: PackedScene) -> void:
	var layer: Layer = Layer.new()
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	if model != null:
		var mesh: ArrayMesh = bake_model(model)
		if VehiclePaint.is_vehicle(model):
			mesh.surface_set_material(0, VehiclePaint.of(def.team))
		mm.mesh = mesh
	else:
		mm.mesh = _hull_mesh(def.kind, def.team)
		layer.lift = HULL_SIZE[def.kind].y * 0.5
	mm.instance_count = battle.definition.max_units_per_side
	mm.visible_instance_count = 0
	layer.node = MultiMeshInstance3D.new()
	layer.node.name = title
	layer.node.multimesh = mm
	# `refresh` interpolates by itself.
	layer.node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(layer.node)
	var burnt: MultiMesh = MultiMesh.new()
	burnt.transform_format = MultiMesh.TRANSFORM_3D
	burnt.mesh = mm.mesh
	burnt.instance_count = WRECKS_MAX
	burnt.visible_instance_count = 0
	layer.wrecks = MultiMeshInstance3D.new()
	layer.wrecks.name = title + "_Wreck"
	layer.wrecks.multimesh = burnt
	layer.wrecks.material_override = VehiclePaint.WRECK
	add_child(layer.wrecks)
	_layers[key] = layer


func _process(_delta: float) -> void:
	if battle == null or _layers.is_empty():
		return
	var camera: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	refresh(Engine.get_physics_interpolation_fraction(), camera.global_position if camera != null else Vector3.INF)


## Writes the instance transforms. `eye` = camera position (Vector3.INF disables culling).
func refresh(fraction: float, eye: Vector3) -> void:
	for key: int in _layers:
		_layers[key].count = 0
	var cull: bool = eye.is_finite()
	var max_d2: float = battle.definition.draw_distance_m * battle.definition.draw_distance_m
	for slot: int in battle.active_slots():
		var def: GroundUnitDef = battle.slot_def(slot)
		var stand: Transform3D = battle.slot_pose(slot, fraction)
		var d2: float = stand.origin.distance_squared_to(eye) if cull else 0.0
		if d2 > max_d2:
			continue
		var far: bool = d2 > far_m * far_m and not def.far_models.is_empty()
		var layer: Layer = _layers.get(_layer_key(battle.slot_team(slot), def, slot % def.look_count(), far))
		if layer == null or layer.count >= layer.node.multimesh.instance_count:
			continue
		stand.origin.y += layer.lift
		layer.node.multimesh.set_instance_transform(layer.count, stand)
		layer.count += 1
	drawn_count = 0
	for key: int in _layers:
		var layer: Layer = _layers[key]
		layer.node.multimesh.visible_instance_count = layer.count
		drawn_count += layer.count
	_refresh_wrecks(eye, max_d2)


func wreck_count() -> int:
	return _wrecks.size()


## Where the wreck of a vehicle that stood at `pose` comes to rest: beside the lane, first on the side that `number`
## says, turned a little. Not finite when there is only water.
func wreck_pose(pose: Transform3D, number: int) -> Transform3D:
	var first: float = 1.0 if number % 2 == 0 else -1.0
	for side: float in [first, -first]:
		var at: Vector3 = pose.origin + pose.basis.x * side * WRECK_ASIDE_M
		var turn: float = (fmod(number * 0.618034, 1.0) - 0.5) * 2.0 * WRECK_TURN
		var forward: Vector3 = (-pose.basis.z).rotated(Vector3.UP, turn)
		if surface == null or not surface.has_ground():
			return Transform3D(Basis.looking_at(forward), at)
		if not surface.is_under_water(at.x, at.z, 0.4):
			var stand: Transform3D = surface.pose(at, forward, LaneBed.HALF)
			return stand.rotated_local(Vector3.BACK, VehiclePaint.WRECK_LEAN.z * first)
	return Transform3D(Basis.IDENTITY, Vector3.INF)


func _on_unit_destroyed(slot: int, team: Team.Faction, _kind: GroundUnitDef.Kind) -> void:
	_wrecks_total += 1
	var pose: Transform3D = battle.slot_pose(slot)
	var stand: Transform3D = wreck_pose(pose, _wrecks_total)
	if not stand.origin.is_finite():
		vehicle_wrecked.emit(pose.origin, false)
		return
	if _wrecks.size() >= WRECKS_MAX:
		_wrecks.remove_at(0)
		wreck_removed.emit()
	var wreck: Wreck = Wreck.new()
	wreck.def = battle.slot_def(slot)
	wreck.team = team
	wreck.look = slot % wreck.def.look_count()
	wreck.stand = stand
	_wrecks.append(wreck)
	vehicle_wrecked.emit(stand.origin, true)


func _refresh_wrecks(eye: Vector3, max_d2: float) -> void:
	for key: int in _layers:
		_layers[key].wreck_count = 0
	for wreck: Wreck in _wrecks:
		var d2: float = wreck.stand.origin.distance_squared_to(eye) if eye.is_finite() else 0.0
		if d2 > max_d2:
			continue
		var far: bool = d2 > far_m * far_m and not wreck.def.far_models.is_empty()
		var layer: Layer = _layers.get(_layer_key(wreck.team, wreck.def, wreck.look, far))
		if layer == null:
			continue
		var stand: Transform3D = wreck.stand
		stand.origin.y += layer.lift
		layer.wrecks.multimesh.set_instance_transform(layer.wreck_count, stand)
		layer.wreck_count += 1
	for key: int in _layers:
		_layers[key].wrecks.multimesh.visible_instance_count = _layers[key].wreck_count


## Height of the instances' origin above the unit position for a layer: 0 for models (origin on
## the ground), half the hull height for box hulls.
func layer_lift(team: Team.Faction, def: GroundUnitDef) -> float:
	var layer: Layer = _layers.get(_layer_key(team, def, 0, false))
	return layer.lift if layer != null else 0.0


## Units of one type drawn in the last frame, whatever their model.
func drawn_of(team: Team.Faction, def: GroundUnitDef) -> int:
	var sum: int = 0
	for look: int in def.look_count():
		for far: bool in [false, true]:
			var layer: Layer = _layers.get(_layer_key(team, def, look, far))
			sum += layer.count if layer != null else 0
	return sum


## One mesh from every MeshInstance3D of `scene` (transforms baked, first surface material kept),
## so a whole vehicle draws as a single MultiMesh instance.
static func bake_model(scene: PackedScene) -> ArrayMesh:
	var root: Node = scene.instantiate()
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var material: Material = null
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var part: MeshInstance3D = node as MeshInstance3D
		if part.mesh == null:
			continue
		var xform: Transform3D = Transform3D.IDENTITY
		var walk: Node = part
		while walk != root and walk != null:
			if walk is Node3D:
				xform = (walk as Node3D).transform * xform
			walk = walk.get_parent()
		for surface: int in part.mesh.get_surface_count():
			tool.append_from(part.mesh, surface, xform)
			if material == null:
				material = part.get_active_material(surface)
	root.free()
	if material != null:
		tool.set_material(material)
	return tool.commit()


## "Red_Tank", and "Red_Tank2" for the second tank type of the same wave.
func _layer_name(team: Team.Faction, def: GroundUnitDef) -> String:
	var same_kind: int = 0
	for other: GroundUnitDef in _types[team]:
		same_kind += 1 if other.kind == def.kind else 0
	var side: String = "Blue" if team == Team.Faction.BLUE else "Red"
	var kind: String = "Tank" if def.kind == GroundUnitDef.Kind.TANK else "Truck"
	return "%s_%s%s" % [side, kind, str(same_kind) if same_kind > 1 else ""]


## Key of the layer of model `look` of `def`, -1 for a unit type outside the waves of that side.
func _layer_key(team: Team.Faction, def: GroundUnitDef, look: int, far: bool) -> int:
	var place: int = _types[team].find(def)
	if place < 0:
		return -1
	return ((int(team) * TYPES_MAX + place) * LOOKS_MAX + look) * 2 + int(far)


func _hull_mesh(kind: GroundUnitDef.Kind, team: Team.Faction) -> Mesh:
	var box: BoxMesh = BoxMesh.new()
	box.size = HULL_SIZE[kind]
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = MapMarkers.team_color(team).darkened(0.25)
	material.roughness = 0.9
	box.material = material
	return box
