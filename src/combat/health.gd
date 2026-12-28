# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Hit points of one unit (docs/03-architecture.md §4.3).
##
## Invariants:
## - `hp` stays in [0, max_hp].
## - `died` is emitted exactly once per life, even when several hits land in the same tick or a
##   `damaged` handler applies more damage re-entrantly; `revive()` starts a new life.
## - Armor is a flat reduction, but any accepted hit deals at least MIN_DAMAGE; hits with
##   `DamageInfo.ignores_armor` (flak) are not reduced.
## - `bullet_factor` scales what a gun round does after armour (hardened ground targets, M8-57); so a
##   round can do less than MIN_DAMAGE, but never nothing.
## - With friendly fire off, hits whose `source_team` equals `team` are ignored. NEUTRAL sources
##   (environment) always apply.
## - Mark (scout ability, M4-01): while marked, raw damage from `marked_by` is multiplied by
##   `mark_multiplier` before armour. The marking ability owns the duration and clears the mark.
## - Network duel, guest side (docs/12 §3.2): with `is_replica` local hits change nothing; HP comes
##   from the host through `sync_hp()`.
## Called from gameplay code in `_physics_process` only; the node itself has no processing.
class_name Health
extends Node

## `applied` is the HP actually removed (after armor, clamped to remaining HP).
signal damaged(applied: float, info: DamageInfo)
## `killer` is the shooter node, or null for environment kills or a freed shooter.
signal died(killer: Node)
signal revived

const MIN_DAMAGE: float = 1.0

@export_range(1.0, 100000.0) var max_hp: float = 100.0
@export_range(0.0, 1000.0) var armor: float = 0.0
## Share of gun damage that gets through, after armour (`GroundUnitDef.bullet_factor`); 1 = all of it.
@export_range(0.05, 2.0) var bullet_factor: float = 1.0
## Armour that gun rounds meet (`GroundUnitDef.roof_armor`); -1 = `armor`.
@export_range(-1.0, 100.0) var bullet_armor: float = -1.0
## Multiplies what a bomb does after armour (`GroundUnitDef.bomb_factor`).
@export_range(0.05, 5.0) var bomb_factor: float = 1.0
@export var team: Team.Faction = Team.Faction.NEUTRAL
## Per-mission setting (MissionDef); off by default.
@export var friendly_fire: bool = false

## True when another device decides about this unit's HP.
var is_replica: bool = false

var hp: float:
	get:
		return _current()

## 1.0 = not marked.
var mark_multiplier: float = 1.0
var marked_by: Team.Faction = Team.Faction.NEUTRAL

var _hp: float = -1.0
var _dead: bool = false


func _ready() -> void:
	if _hp < 0.0:
		_hp = max_hp


## Takes max HP, armor and team from an AircraftDef (or any unit definition with the same fields)
## and starts at full health.
func configure(
	p_max_hp: float, p_armor: float, p_team: Team.Faction, p_bullet_factor: float = 1.0, p_bullet_armor: float = -1.0
) -> void:
	assert(p_max_hp > 0.0, "Health.configure: max_hp must be > 0")
	assert(p_armor >= 0.0, "Health.configure: armor must be >= 0")
	max_hp = p_max_hp
	armor = p_armor
	bullet_factor = p_bullet_factor
	bullet_armor = p_bullet_armor
	team = p_team
	_hp = max_hp
	_dead = false
	clear_mark()


func is_dead() -> bool:
	return _dead


## Fraction of HP left, 0..1 (HUD).
func ratio() -> float:
	return _current() / max_hp


## Applies one hit and returns the HP removed (0 when ignored).
func apply_damage(info: DamageInfo) -> float:
	if info == null or _dead or is_replica or not (info.amount > 0.0):
		return 0.0
	if not friendly_fire and info.source_team == team and team != Team.Faction.NEUTRAL:
		return 0.0
	var current: float = _current()
	var raw: float = info.amount
	if is_marked() and info.source_team == marked_by:
		raw *= mark_multiplier
	var is_bullet: bool = info.type == DamageInfo.Type.BULLET
	var plate: float = bullet_armor if is_bullet and bullet_armor >= 0.0 else armor
	var effective: float = maxf(raw if info.ignores_armor else raw - plate, MIN_DAMAGE)
	if is_bullet:
		effective *= bullet_factor
	elif info.is_bomb:
		effective *= bomb_factor
	var applied: float = minf(effective, current)
	_hp = current - applied
	var killed: bool = _hp <= 0.0
	if killed:
		_hp = 0.0
		# Set before emitting so re-entrant hits from signal handlers are ignored.
		_dead = true
	damaged.emit(applied, info)
	if killed:
		died.emit(info.source_node())
	return applied


## Replica only: takes over the HP decided by the host, with the same signals as a local hit.
func sync_hp(value: float, source: Node, source_team: Team.Faction) -> void:
	if not is_replica or _dead:
		return
	var lost: float = _current() - clampf(value, 0.0, max_hp)
	_hp = clampf(value, 0.0, max_hp)
	_dead = _hp <= 0.0
	if lost > 0.0:
		damaged.emit(lost, DamageInfo.new(lost, DamageInfo.Type.BULLET, source_team, source))
	if _dead:
		died.emit(source)


## Marks the unit: damage from `by_team` is multiplied by `multiplier` (>= 1) until `clear_mark()`.
func set_mark(multiplier: float, by_team: Team.Faction) -> void:
	assert(multiplier >= 1.0, "Health.set_mark: multiplier must be >= 1")
	mark_multiplier = multiplier
	marked_by = by_team


func clear_mark() -> void:
	mark_multiplier = 1.0
	marked_by = Team.Faction.NEUTRAL


func is_marked() -> bool:
	return mark_multiplier > 1.0 and marked_by != Team.Faction.NEUTRAL


## Restores HP (clamped to max_hp); has no effect on a dead unit.
func heal(amount: float) -> float:
	if _dead or not (amount > 0.0):
		return 0.0
	var current: float = _current()
	var healed: float = minf(amount, max_hp - current)
	_hp = current + healed
	return healed


## Starts a new life at full HP (respawn, M2-07).
func revive() -> void:
	_hp = max_hp
	clear_mark()
	var was_dead: bool = _dead
	_dead = false
	if was_dead:
		revived.emit()


func _current() -> float:
	# Before _ready (pure unit tests without a tree) HP defaults to max_hp.
	return max_hp if _hp < 0.0 else _hp
