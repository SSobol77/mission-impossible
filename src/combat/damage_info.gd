# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## One damage event delivered to a Health component (docs/03-architecture.md §4.3).
## Immutable by convention after construction: producers create one per hit and never reuse it.
class_name DamageInfo
extends RefCounted

enum Type { BULLET = 0, EXPLOSIVE = 1, MISSILE = 2, COLLISION = 3 }

## Raw damage before armor; must be > 0 to have any effect.
var amount: float
var type: Type
## Team of the shooter; used for the friendly-fire rule. NEUTRAL = environment (crash, debris).
var source_team: Team.Faction
## True for weapons whose damage is not reduced by armour (`WeaponDef.ignores_armor`).
var ignores_armor: bool = false
## True for a bomb of an aircraft (`GroundUnitDef.bomb_factor`); tank shells explode too, but are none.
var is_bomb: bool = false
## Weak reference to the shooter so a pending hit never keeps a destroyed node alive.
var _source_ref: WeakRef


func _init(
	p_amount: float,
	p_type: Type = Type.BULLET,
	p_source_team: Team.Faction = Team.Faction.NEUTRAL,
	p_source_node: Node = null,
) -> void:
	amount = p_amount
	type = p_type
	source_team = p_source_team
	_source_ref = weakref(p_source_node) if p_source_node != null else null


## The shooter node, or null when there was none or it has been freed since the shot.
func source_node() -> Node:
	if _source_ref == null:
		return null
	var node: Object = _source_ref.get_ref()
	if node == null or not is_instance_valid(node):
		return null
	return node as Node


static func type_name(value: Type) -> String:
	match value:
		Type.BULLET:
			return "bullet"
		Type.EXPLOSIVE:
			return "explosive"
		Type.MISSILE:
			return "missile"
		Type.COLLISION:
			return "collision"
	return "unknown"
