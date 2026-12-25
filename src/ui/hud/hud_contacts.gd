# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## What the mission HUD tracks (M3-06): the player, spawned units (from Spawner signals, no
## polling) and the ground positions of objective markers. Shared by the radar and the off-screen
## indicators; read-only.
class_name HudContacts
extends RefCounted

enum Kind { ENEMY = 0, ALLY = 1, OBJECTIVE = 2 }

const COLORS: Array[Color] = [Color(1.0, 0.36, 0.24), Color(0.36, 0.62, 1.0), Color(1.0, 0.84, 0.25)]
## Accessibility role of each Kind (colour-blind palette, M7-09).
const ROLES: Array[Accessibility.Role] = [Accessibility.Role.RED, Accessibility.Role.BLUE, Accessibility.Role.OBJECTIVE]

var player: Aircraft
var player_team: Team.Faction = Team.Faction.BLUE
var units: Array[Node3D] = []
## Objective marker id -> ground position; only markers of ACTIVE objectives.
var objective_points: Dictionary[StringName, Vector2] = {}


func bind_spawner(spawner: Spawner) -> void:
	units = spawner.active_units()
	spawner.unit_spawned.connect(func(unit: Node3D, _group: StringName) -> void: units.append(unit))
	spawner.unit_despawned.connect(func(unit: Node3D, _group: StringName) -> void: units.erase(unit))


## Display colour of a contact kind: the colour of its clan; follows the colour-blind palette.
static func color(kind: Kind) -> Color:
	if HomeSide.side == Team.Faction.RED and kind != Kind.OBJECTIVE:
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
