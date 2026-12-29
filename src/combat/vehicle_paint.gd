# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Paint of the ground vehicles (M8-65). Both clans drive the same models (assets/ground/vehicles, made by
## tools/gen_ground_vehicles.py); the material gives them the camouflage of the clan the player sees them with:
## winter for Blue, autumn for Red, as on the aircraft. A burnt-out vehicle is the same model in soot.
class_name VehiclePaint
extends RefCounted

const FOLDER: String = "res://assets/ground/vehicles/"
const BLUE: Material = preload("res://assets/palette/pal_neu_vehicle_blue.tres")
const RED: Material = preload("res://assets/palette/pal_neu_vehicle_red.tres")
const WRECK: Material = preload("res://assets/palette/pal_neu_vehicle_wreck.tres")
const TURRET: String = "Turret"
## A burnt-out vehicle has settled a little to one side and its turret hangs askew.
const WRECK_LEAN: Vector3 = Vector3(0.03, 0.0, 0.06)
const WRECK_TURRET: Vector3 = Vector3(0.07, 0.6, -0.09)


## True for the models of this folder; the others keep the palette and are left alone.
static func is_vehicle(scene: PackedScene) -> bool:
	return scene != null and scene.resource_path.begins_with(FOLDER)


## Camouflage of a unit that fights for `team`.
static func of(team: Team.Faction) -> Material:
	return BLUE if HomeSide.shown(team) == Team.Faction.BLUE else RED


## A new model of `scene`, painted for `team`.
static func build(scene: PackedScene, team: Team.Faction) -> Node3D:
	var model: Node3D = scene.instantiate() as Node3D
	if is_vehicle(scene):
		_cover(model, of(team))
	return model


## The burnt-out state of `scene`.
static func build_wreck(scene: PackedScene) -> Node3D:
	var model: Node3D = scene.instantiate() as Node3D
	_cover(model, WRECK)
	model.rotation = WRECK_LEAN
	var turret: Node3D = model.find_child(TURRET, true, false) as Node3D
	if turret != null:
		turret.rotation = WRECK_TURRET
	return model


static func _cover(model: Node3D, material: Material) -> void:
	var parts: Array[Node] = model.find_children("*", "MeshInstance3D", true, false)
	parts.append(model)
	for node: Node in parts:
		var part: MeshInstance3D = node as MeshInstance3D
		if part == null or part.mesh == null:
			continue
		for surface: int in part.mesh.get_surface_count():
			part.set_surface_override_material(surface, material)
