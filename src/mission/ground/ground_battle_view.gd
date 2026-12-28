# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Presentation of a GroundBattle (M4-04): MultiMesh layers per side and unit type of its waves
## (M8-59: a wave can mix heavy tanks and armoured carriers), positions interpolated between battle
## ticks, units beyond `GroundBattleDef.draw_distance_m` from the active camera culled (LOD).
##
## A type with several models (M8-65) has one layer per model: the units take turns by their slot number. Types with
## `far_models` have a second, lighter layer from `FAR_M` on. An empty layer costs no draw call. Every model is baked
## into one mesh; units without a model fall back to a box hull. Units stand on the ground (`GroundBattle.slot_pose`).
## Reads the battle only through its query methods; never mutates it (`_process` is presentation).
class_name GroundBattleView
extends Node3D

## Hull size (x = width, y = height, z = length) per kind.
const HULL_SIZE: Dictionary[GroundUnitDef.Kind, Vector3] = {
	GroundUnitDef.Kind.TANK: Vector3(3.4, 1.8, 5.6),
	GroundUnitDef.Kind.TRUCK: Vector3(2.4, 2.4, 6.0),
}

## Distance from the camera (m) from which the lighter models are drawn.
const FAR_M: float = 220.0
const LOOKS_MAX: int = 16
const TYPES_MAX: int = 64


class Layer:
	extends RefCounted
	var node: MultiMeshInstance3D
	## Height of the instance origin above the unit's ground position (box hulls are centred).
	var lift: float = 0.0
	var count: int = 0


var battle: GroundBattle
## Units drawn in the last frame (all layers).
var drawn_count: int = 0

var _layers: Dictionary[int, Layer] = {}
## Unit types of each side in the order of its wave; the place in the list is part of the layer key.
var _types: Dictionary[Team.Faction, Array] = {}


## Builds the MultiMesh layers for `p_battle` (call after `GroundBattle.setup`).
func bind(p_battle: GroundBattle) -> void:
	battle = p_battle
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
	add_child(layer.node)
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
		var far: bool = d2 > FAR_M * FAR_M and not def.far_models.is_empty()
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
