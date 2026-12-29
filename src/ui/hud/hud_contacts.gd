# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## What the mission HUD tracks (M3-06): the player, spawned units (from Spawner signals, no
## polling) and the ground positions of objective markers. Shared by the radar and the off-screen
## indicators; read-only.
class_name HudContacts
extends RefCounted

enum Kind { ENEMY = 0, ALLY = 1, OBJECTIVE = 2, PHOTO = 3 }

const COLORS: Array[Color] = [
	Color(1.0, 0.36, 0.24), Color(0.36, 0.62, 1.0), Color(1.0, 0.84, 0.25), Color(0.16, 0.6, 1.0)
]
## Accessibility role of each Kind (colour-blind palette, M7-09).
const ROLES: Array[Accessibility.Role] = [
	Accessibility.Role.RED, Accessibility.Role.BLUE, Accessibility.Role.OBJECTIVE, Accessibility.Role.BLUE
]

## More marks than this hide the targets instead of showing them.
const MAX_OBJECTIVE_UNITS: int = 4

var player: Aircraft
var player_team: Team.Faction = Team.Faction.BLUE
var units: Array[Node3D] = []
## Objective marker id -> ground position; only markers of ACTIVE objectives.
var objective_points: Dictionary[StringName, Vector2] = {}
## What there is to do at a point (M8-64): PHOTO, ENEMY = destroy; OBJECTIVE when it is not listed.
var point_kinds: Dictionary[StringName, Kind] = {}
## Number of a point within its objective, counted from 1; it stays when other points are done.
var point_numbers: Dictionary[StringName, int] = {}
## Living units that the active objectives ask to destroy, nearest first, at most `MAX_OBJECTIVE_UNITS` (M8-38).
var objective_units: Array[Node3D] = []
## All of them, however many (M8-73): their frames are red.
var wanted_units: Array[Node3D] = []

var _spawner: Spawner


func bind_spawner(spawner: Spawner) -> void:
	_spawner = spawner
	units = spawner.active_units()
	spawner.unit_spawned.connect(func(unit: Node3D, _group: StringName) -> void: units.append(unit))
	spawner.unit_despawned.connect(
		func(unit: Node3D, _group: StringName) -> void:
			units.erase(unit)
			objective_units.erase(unit)
			wanted_units.erase(unit)
	)


## Finds `objective_units` again: units of the group a tutorial step wants destroyed, and units of the target groups
## and target markers of destroy objectives.
func refresh_objective_units(runtimes: Array[ObjectiveRuntime]) -> void:
	objective_units.clear()
	wanted_units.clear()
	if _spawner == null or player == null:
		return
	var groups: Array[StringName] = []
	var markers: Array[StringName] = []
	for runtime: ObjectiveRuntime in runtimes:
		if not runtime.is_active():
			continue
		var step: TutorialStepDef = runtime.current_step()
		if step != null and step.check == TutorialStepDef.Check.DESTROY_GROUP:
			groups.append(step.target_group)
		var destroy: DestroyTargetsDef = runtime.def as DestroyTargetsDef
		if destroy != null:
			groups.append_array(destroy.target_groups())
			markers.append_array(destroy.target_markers)
	if groups.is_empty() and markers.is_empty():
		return
	var found: Array[Node3D] = []
	for unit: Node3D in units:
		if unit_alive(unit) and unit_team(unit) != player_team:
			if groups.has(_spawner.group_of(unit)) or markers.has(_spawner.marker_of(unit)):
				found.append(unit)
	var from: Vector3 = player.flight.position
	found.sort_custom(
		func(a: Node3D, b: Node3D) -> bool:
			return from.distance_squared_to(unit_position(a)) < from.distance_squared_to(unit_position(b))
	)
	wanted_units.assign(found)
	objective_units.assign(found.slice(0, MAX_OBJECTIVE_UNITS))


## Finds the places that the active objectives still need: photographs already taken and targets already destroyed are
## left out (M8-64).
func refresh_points(runtimes: Array[ObjectiveRuntime], world: MissionWorld) -> void:
	objective_points.clear()
	point_kinds.clear()
	point_numbers.clear()
	for runtime: ObjectiveRuntime in runtimes:
		if not runtime.is_active():
			continue
		var destroy: DestroyTargetsDef = runtime.def as DestroyTargetsDef
		var number: int = 0
		for id: StringName in runtime.def.referenced_markers():
			number += 1
			var place: Vector2 = world.marker_position(id)
			if place == Vector2.INF or runtime.photographed.has(id):
				continue
			var kind: Kind = Kind.PHOTO if runtime.def is ReconTargetsDef else Kind.OBJECTIVE
			if destroy != null and destroy.target_markers.has(id):
				if world.marker_units_total(id) > 0 and world.marker_units_alive(id) == 0:
					continue
				kind = Kind.ENEMY
			objective_points[id] = place
			point_kinds[id] = kind
			point_numbers[id] = number


func point_kind(id: StringName) -> Kind:
	return point_kinds.get(id, Kind.OBJECTIVE)


func has_photo_points() -> bool:
	return point_kinds.values().has(Kind.PHOTO)


## True when holding the camera of the scout would photograph a place now.
static func photo_in_reach(runtimes: Array[ObjectiveRuntime], world: MissionWorld) -> bool:
	if not world.player_alive() or not world.player_has_recon_camera():
		return false
	var at: Vector2 = world.player_ground_position()
	for runtime: ObjectiveRuntime in runtimes:
		var recon: ReconTargetsDef = runtime.def as ReconTargetsDef
		if recon == null or not recon.requires_camera or not runtime.is_active():
			continue
		for id: StringName in recon.target_markers:
			var is_open: bool = not runtime.photographed.has(id)
			if is_open and at.distance_to(world.marker_position(id)) <= recon.photo_range_m:
				return true
	return false


## Display colour of a contact kind: the colour of its clan; follows the colour-blind palette.
static func color(kind: Kind) -> Color:
	if HomeSide.side == Team.Faction.RED and kind <= Kind.ALLY:
		kind = Kind.ALLY if kind == Kind.ENEMY else Kind.ENEMY
	return Accessibility.pick(COLORS[kind], ROLES[kind])


static func unit_alive(unit: Node3D) -> bool:
	var health: Health = unit.get(&"health")
	return health != null and not health.is_dead()


static func unit_team(unit: Node3D) -> Team.Faction:
	var health: Health = unit.get(&"health")
	return health.team if health != null else Team.Faction.NEUTRAL


## World position used for screen placement (aircraft at flight height, ground units on the ground).
static func unit_position(unit: Node3D) -> Vector3:
	var aircraft: Aircraft = unit as Aircraft
	return aircraft.flight.position if aircraft != null else unit.global_position


func kind_of(unit: Node3D) -> Kind:
	return Kind.ALLY if unit_team(unit) == player_team else Kind.ENEMY


## The unit the player's Mark currently paints (null when none).
func marked_target() -> CombatTarget:
	if player == null or player.mark_ability == null:
		return null
	return player.mark_ability.target


## True when `unit` is the one the player's Mark paints.
func is_marked(unit: Node3D) -> bool:
	var marked: CombatTarget = marked_target()
	return marked != null and unit.get(&"combat_target") == marked


func player_ground() -> Vector2:
	return Vector2(player.flight.position.x, player.flight.position.z)
