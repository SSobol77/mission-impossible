# SPDX-License-Identifier: GPL-2.0-only
## Presentation of a GroundBattle (M4-04): one MultiMesh per side and unit kind (tank, truck),
## positions interpolated between battle ticks, units beyond `GroundBattleDef.draw_distance_m` from
## the active camera culled (LOD). Placeholder box hulls until the ground unit models land (M7).
## Reads the battle only through its query methods; never mutates it (`_process` is presentation).
class_name GroundBattleView
extends Node3D

const KINDS: Array[GroundUnitDef.Kind] = [GroundUnitDef.Kind.TANK, GroundUnitDef.Kind.TRUCK]
## Hull size (x = width, y = height, z = length) per kind.
const HULL_SIZE: Dictionary[GroundUnitDef.Kind, Vector3] = {
	GroundUnitDef.Kind.TANK: Vector3(3.4, 1.8, 5.6),
	GroundUnitDef.Kind.TRUCK: Vector3(2.4, 2.4, 6.0),
}

var battle: GroundBattle
## Units drawn in the last frame (all layers).
var drawn_count: int = 0

var _layers: Dictionary[int, MultiMeshInstance3D] = {}


## Builds the MultiMesh layers for `p_battle` (call after `GroundBattle.setup`).
func bind(p_battle: GroundBattle) -> void:
	battle = p_battle
	for child: Node in get_children():
		child.queue_free()
	_layers.clear()
	var capacity: int = battle.definition.max_units_per_side
	for team: Team.Faction in [Team.Faction.BLUE, Team.Faction.RED]:
		for kind: GroundUnitDef.Kind in KINDS:
			var mm: MultiMesh = MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = _hull_mesh(kind, team)
			mm.instance_count = capacity
			mm.visible_instance_count = 0
			var layer: MultiMeshInstance3D = MultiMeshInstance3D.new()
			layer.name = (
				"%s_%s"
				% [
					"Blue" if team == Team.Faction.BLUE else "Red",
					"Tank" if kind == GroundUnitDef.Kind.TANK else "Truck"
				]
			)
			layer.multimesh = mm
			add_child(layer)
			_layers[_layer_key(team, kind)] = layer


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
		var key: int = _layer_key(battle.slot_team(slot), def.kind)
		if not _layers.has(key):
			continue
		var at: Vector3 = battle.slot_position(slot, fraction)
		if cull and at.distance_squared_to(eye) > max_d2:
			continue
		var size: Vector3 = HULL_SIZE[def.kind]
		var basis: Basis = Basis.looking_at(battle.slot_forward(slot), Vector3.UP)
		var mm: MultiMesh = _layers[key].multimesh
		var index: int = counts[key]
		if index >= mm.instance_count:
			continue
		mm.set_instance_transform(index, Transform3D(basis, at + Vector3.UP * size.y * 0.5))
		counts[key] = index + 1
	drawn_count = 0
	for key: int in _layers:
		var mm: MultiMesh = _layers[key].multimesh
		mm.visible_instance_count = counts[key]
		drawn_count += counts[key]


func _layer_key(team: Team.Faction, kind: GroundUnitDef.Kind) -> int:
	return int(team) * 16 + int(kind)


func _hull_mesh(kind: GroundUnitDef.Kind, team: Team.Faction) -> Mesh:
	var box: BoxMesh = BoxMesh.new()
	box.size = HULL_SIZE[kind]
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = MapMarkers.team_color(team).darkened(0.25)
	material.roughness = 0.9
	box.material = material
	return box
