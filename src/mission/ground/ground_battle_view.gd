# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Presentation of a GroundBattle (M4-04): one MultiMesh per side and unit type of its waves
## (M8-59: a wave can mix heavy tanks and armoured carriers), positions interpolated between battle
## ticks, units beyond `GroundBattleDef.draw_distance_m` from the active camera culled (LOD). Each
## layer draws the `GroundUnitDef.model` baked into one mesh (M4-07); units without a model fall back
## to a box hull. Reads the battle only through its query methods; never mutates it
## (`_process` is presentation).
class_name GroundBattleView
extends Node3D

## Hull size (x = width, y = height, z = length) per kind.
const HULL_SIZE: Dictionary[GroundUnitDef.Kind, Vector3] = {
	GroundUnitDef.Kind.TANK: Vector3(3.4, 1.8, 5.6),
	GroundUnitDef.Kind.TRUCK: Vector3(2.4, 2.4, 6.0),
}

var battle: GroundBattle
## Units drawn in the last frame (all layers).
var drawn_count: int = 0

var _layers: Dictionary[int, MultiMeshInstance3D] = {}
## Height of the instance origin above the unit's ground position, per layer (box hulls are centred).
var _lift: Dictionary[int, float] = {}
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
	_lift.clear()
	_types.clear()
	var capacity: int = battle.definition.max_units_per_side
	for team: Team.Faction in [Team.Faction.BLUE, Team.Faction.RED]:
		_types[team] = []
		for def: GroundUnitDef in battle.definition.wave_for(team):
			if def == null or _types[team].has(def):
				continue
			_types[team].append(def)
			var mm: MultiMesh = MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			var key: int = _layer_key(team, def)
			mm.mesh = bake_model(def.model) if def.model != null else _hull_mesh(def.kind, team)
			_lift[key] = 0.0 if def.model != null else HULL_SIZE[def.kind].y * 0.5
			mm.instance_count = capacity
			mm.visible_instance_count = 0
			var layer: MultiMeshInstance3D = MultiMeshInstance3D.new()
			layer.name = _layer_name(team, def)
			layer.multimesh = mm
			add_child(layer)
			_layers[key] = layer


func _process(_delta: float) -> void:
	if battle == null or _layers.is_empty():
		return
	var camera: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	refresh(Engine.get_physics_interpolation_fraction(), camera.global_position if camera != null else Vector3.INF)


## Writes the instance transforms. `eye` = camera position (Vector3.INF disables culling).
func refresh(fraction: float, eye: Vector3) -> void:
	var counts: Dictionary[int, int] = {}
	for key: int in _layers:
		counts[key] = 0
	var cull: bool = eye.is_finite()
	var max_d2: float = battle.definition.draw_distance_m * battle.definition.draw_distance_m
	for slot: int in battle.active_slots():
		var def: GroundUnitDef = battle.slot_def(slot)
		var key: int = _layer_key(battle.slot_team(slot), def)
		if not _layers.has(key):
			continue
		var at: Vector3 = battle.slot_position(slot, fraction)
		if cull and at.distance_squared_to(eye) > max_d2:
			continue
		var basis: Basis = Basis.looking_at(battle.slot_forward(slot), Vector3.UP)
		var mm: MultiMesh = _layers[key].multimesh
		var index: int = counts[key]
		if index >= mm.instance_count:
			continue
		mm.set_instance_transform(index, Transform3D(basis, at + Vector3.UP * _lift[key]))
		counts[key] = index + 1
	drawn_count = 0
	for key: int in _layers:
		var mm: MultiMesh = _layers[key].multimesh
		mm.visible_instance_count = counts[key]
		drawn_count += counts[key]


## Height of the instances' origin above the unit position for a layer: 0 for models (origin on
## the ground), half the hull height for box hulls.
func layer_lift(team: Team.Faction, def: GroundUnitDef) -> float:
	return _lift.get(_layer_key(team, def), 0.0)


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


## Key of the layer of `def`, -1 for a unit type outside the waves of that side.
func _layer_key(team: Team.Faction, def: GroundUnitDef) -> int:
	var place: int = _types[team].find(def)
	return int(team) * 64 + place if place >= 0 else -1


func _hull_mesh(kind: GroundUnitDef.Kind, team: Team.Faction) -> Mesh:
	var box: BoxMesh = BoxMesh.new()
	box.size = HULL_SIZE[kind]
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = MapMarkers.team_color(team).darkened(0.25)
	material.roughness = 0.9
	box.material = material
	return box
