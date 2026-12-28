# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Static definition of one ground unit type (docs/04-aircraft-units.md §3). Lives in
## `content/units/*.tres`. Units: metres, seconds, degrees.
class_name GroundUnitDef
extends Resource

enum Kind { AA_GUN = 0, SAM = 1, RADAR = 2, TANK = 3, TRUCK = 4, STRUCTURE = 5 }

@export_group("Identity")
@export var id: StringName = &""
@export var name_key: StringName = &""
@export var kind: Kind = Kind.AA_GUN
@export var team: Team.Faction = Team.Faction.RED

@export_group("Durability")
@export_range(1, 100000) var max_hp: int = 80
@export_range(0, 100) var armor: int = 0
## Share of the damage of a gun round (`DamageInfo.Type.BULLET`) that gets through, after armour. 1 = a soft target;
## concrete, steel and dug-in sites take little from guns and full damage from bombs, so that strikes need bombers.
## Above 1 = weak from above (open-topped carriers). Ground units hit each other without this factor.
@export_range(0.05, 2.0, 0.01) var bullet_factor: float = 1.0
## Armour that meets the gun rounds of an aircraft (M8-75): from above a tank shows its thin roof and the engine grille.
## -1 = the same as `armor`. Bombs, missiles and the shells of other vehicles meet `armor`.
@export_range(-1, 100) var roof_armor: int = -1
## Multiplies what a bomb does after armour (M8-75): one that lands on a tank destroys it.
@export_range(0.05, 5.0, 0.05) var bomb_factor: float = 1.0
@export_range(0.5, 200.0, 0.1, "suffix:m") var collision_radius: float = 3.0

@export_group("Weapon")
## Content id of the WeaponDef in `content/weapons/`; empty for unarmed units.
@export var weapon_id: StringName = &""
## Turret yaw speed.
@export_range(0.0, 720.0, 1.0, "suffix:deg/s") var traverse_speed: float = 60.0
## The turret fires only while its yaw is within this angle of the aim solution.
@export_range(0.1, 45.0, 0.1, "suffix:deg") var fire_tolerance_deg: float = 4.0
## Random aim error half-angle per round, indexed by Difficulty.Level (Recruit, Pilot, Ace).
@export var aim_error_deg: PackedFloat32Array = PackedFloat32Array([6.0, 3.5, 1.5])
## Seconds before a newly acquired target is engaged.
@export_range(0.0, 10.0, 0.05, "suffix:s") var reaction_time: float = 0.6
## Ranging shots of an AA gun (M8-42): the first rounds at every newly engaged target always miss and warn the pilot.
@export_range(0, 50) var ranging_rounds: int = 0
## Distance at which a ranging shot passes the hull of the target.
@export_range(0.0, 100.0, 0.5, "suffix:m") var ranging_miss_m: float = 15.0

@export_group("SAM / radar")
## SAM lock time while a linked radar station of the same team is alive.
@export_range(0.1, 30.0, 0.05, "suffix:s") var lock_time_s: float = 2.0
## SAM lock time without a living linked radar station.
@export_range(0.1, 60.0, 0.05, "suffix:s") var lock_time_without_radar_s: float = 5.0
## A SAM links to the nearest radar station of its team within this distance.
@export_range(0.0, 10000.0, 10.0, "suffix:m") var radar_link_range_m: float = 1500.0
## Radar station: hostile aircraft within this distance are revealed to its team.
@export_range(0.0, 10000.0, 10.0, "suffix:m") var radar_range_m: float = 0.0

@export_group("Ground battle")
## Lane speed of mobile units (tanks, trucks); 0 = static.
@export_range(0.0, 40.0, 0.1, "suffix:m/s") var move_speed: float = 0.0
## Damage of one ground shot (before armour); 0 = no ground weapon.
@export_range(0.0, 1000.0, 0.5) var ground_damage: float = 0.0
## Seconds between ground shots.
@export_range(0.1, 30.0, 0.05, "suffix:s") var ground_fire_interval_s: float = 2.5
## Ground engagement range; unarmed units halt when an enemy is this close.
@export_range(0.0, 2000.0, 1.0, "suffix:m") var ground_range_m: float = 0.0
## Probability that one ground shot hits.
@export_range(0.0, 1.0, 0.01) var ground_accuracy: float = 0.7
## Presence weight at capture points (0 = cannot capture).
@export_range(0.0, 10.0, 0.1) var capture_weight: float = 0.0

@export_group("Presentation")
## Visual model (glTF scene, origin on the ground, forward = -Z). Lane units are drawn from it in
## bulk by `GroundBattleView`; null falls back to a box hull.
@export var model: PackedScene
## Further models of the same unit type (M8-65): the units of a battle take turns, so a column is not one vehicle
## copied many times. Only the picture differs, never the values above.
@export var more_models: Array[PackedScene] = []
## Lighter models for a great distance, one for `model` and one for each of `more_models`; empty = none.
@export var far_models: Array[PackedScene] = []
## Destroyed state (glTF scene, same origin as `model`) of a unit whose scene has no rubble of its own. A vehicle of
## assets/ground/vehicles needs none: its wreck is the same model, burnt out.
@export var rubble_model: PackedScene
## Rests on the water or on pillars, not on the ground below it (boats, ships, bridge spans).
@export var floats: bool = false


func aim_error_for(level: Difficulty.Level) -> float:
	return aim_error_deg[level] if level < aim_error_deg.size() else aim_error_deg[aim_error_deg.size() - 1]


## Armour against gun rounds.
func bullet_armor() -> int:
	return armor if roof_armor < 0 else roof_armor


## Model number `look` (any number: the models take turns); null without a model.
func model_of(look: int) -> PackedScene:
	if model == null or more_models.is_empty():
		return model
	var place: int = look % (more_models.size() + 1)
	return model if place == 0 else more_models[place - 1]


func look_count() -> int:
	return more_models.size() + 1


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if id == &"":
		errors.append("id must not be empty")
	if max_hp <= 0:
		errors.append("max_hp must be > 0 (got %d)" % max_hp)
	if armor < 0:
		errors.append("armor must be >= 0 (got %d)" % armor)
	if not (bullet_factor > 0.0) or bullet_factor > 2.0:
		errors.append("bullet_factor must be within (0, 2] (got %s)" % bullet_factor)
	if not (collision_radius > 0.0):
		errors.append("collision_radius must be > 0 (got %s)" % collision_radius)
	if weapon_id != &"":
		if not (traverse_speed > 0.0):
			errors.append("armed unit needs traverse_speed > 0")
		if aim_error_deg.size() != Difficulty.COUNT:
			errors.append("aim_error_deg needs %d entries (got %d)" % [Difficulty.COUNT, aim_error_deg.size()])
		for value: float in aim_error_deg:
			if value < 0.0 or value > 45.0:
				errors.append("aim_error_deg values must be within [0, 45] (got %s)" % value)
	if reaction_time < 0.0:
		errors.append("reaction_time must be >= 0")
	if ranging_rounds < 0 or ranging_miss_m < 0.0:
		errors.append("ranging_rounds and ranging_miss_m must be >= 0")
	_validate_ground_battle(errors)
	if more_models.has(null) or far_models.has(null):
		errors.append("more_models and far_models must not have empty entries")
	if not far_models.is_empty() and far_models.size() != look_count():
		errors.append("far_models needs %d entries (got %d)" % [look_count(), far_models.size()])
	if kind == Kind.SAM:
		if weapon_id == &"":
			errors.append("SAM needs a weapon_id (missile)")
		if lock_time_without_radar_s < lock_time_s:
			errors.append("lock_time_without_radar_s must be >= lock_time_s")
	if kind == Kind.RADAR and not (radar_range_m > 0.0):
		errors.append("radar station needs radar_range_m > 0")
	if kind == Kind.STRUCTURE:
		if model == null:
			errors.append("structure needs a model")
		if weapon_id != &"":
			errors.append("structure must be unarmed (weapon_id must be empty)")
	return errors


## True for units that take part in the lane battle (tanks, trucks).
func is_lane_unit() -> bool:
	return kind == Kind.TANK or kind == Kind.TRUCK


func _validate_ground_battle(errors: PackedStringArray) -> void:
	if move_speed < 0.0 or ground_damage < 0.0 or ground_range_m < 0.0 or capture_weight < 0.0:
		errors.append("move_speed, ground_damage, ground_range_m and capture_weight must be >= 0")
	if ground_accuracy < 0.0 or ground_accuracy > 1.0:
		errors.append("ground_accuracy must be within [0, 1] (got %s)" % ground_accuracy)
	if not (ground_fire_interval_s > 0.0):
		errors.append("ground_fire_interval_s must be > 0")
	if is_lane_unit():
		if not (move_speed > 0.0):
			errors.append("lane unit needs move_speed > 0")
		if not (ground_range_m > 0.0):
			errors.append("lane unit needs ground_range_m > 0 (engagement / halt distance)")
	if kind == Kind.TANK and not (ground_damage > 0.0):
		errors.append("tank needs ground_damage > 0")
