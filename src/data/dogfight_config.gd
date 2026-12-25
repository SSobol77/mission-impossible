# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Setup of the dogfight sandbox (M2-09): enemy count, AA guns, difficulty and the arena layout.
## Defaults live in `content/missions/test_flight/dogfight.tres`; the menu overrides the counts and
## difficulty and picks the map through scene parameters (`with_params`).
class_name DogfightConfig
extends Resource

const MAX_FIGHTERS: int = 8

@export_range(1, MAX_FIGHTERS) var enemy_fighters: int = 3
## Number of AA guns placed, taken in order from `aa_positions`.
@export_range(0, 6) var aa_guns: int = 2
@export var difficulty: Difficulty.Level = Difficulty.Level.PILOT
## Seconds before a destroyed enemy fighter re-enters at its spawn point (keeps the fight going).
@export_range(0.0, 60.0, 0.5, "suffix:s") var enemy_respawn_delay: float = 6.0
@export var enemy_aircraft: AircraftDef
@export var aa_unit: GroundUnitDef
## AI profile per difficulty, indexed by `Difficulty.Level`.
@export var ai_profiles: Array[AiProfileDef] = []
## Maps to choose from; the first one is the default.
@export var maps: Array[SkirmishMapDef] = []
@export var map_index: int = 0
## Distance between the enemy fighters at their spawn, along X.
@export var enemy_spacing: float = 90.0
## Fly the player with the AI (attract mode, video capture, soak tests).
@export var player_autopilot: bool = false


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if enemy_aircraft == null:
		errors.append("enemy_aircraft missing")
	if aa_guns > 0 and aa_unit == null:
		errors.append("aa_unit missing")
	if ai_profiles.size() != Difficulty.COUNT:
		errors.append("ai_profiles needs one profile per difficulty")
	if map_index < 0 or map_index >= maps.size():
		errors.append("map_index names no map")
	for map: SkirmishMapDef in maps:
		for error: String in map.validate():
			errors.append("map %s: %s" % [map.id, error])
		if aa_guns > map.aa_positions.size():
			errors.append("map %s: aa_guns exceeds aa_positions" % map.id)
	return errors


func profile() -> AiProfileDef:
	return ai_profiles[difficulty]


func map() -> SkirmishMapDef:
	return maps[map_index]


func enemy_spawn_point(index: int) -> Vector2:
	var offset: float = (index - (enemy_fighters - 1) * 0.5) * enemy_spacing
	return map().enemy_spawn + Vector2(offset, 0.0)


## Copy with `params` applied (keys: map, fighters, aa_guns, difficulty, autopilot), values clamped.
func with_params(params: Dictionary) -> DogfightConfig:
	var copy: DogfightConfig = duplicate() as DogfightConfig
	var wanted: String = str(params.get("map", ""))
	for i: int in maps.size():
		if String(maps[i].id) == wanted:
			copy.map_index = i
	copy.enemy_fighters = clampi(_int_param(params, "fighters", enemy_fighters), 1, MAX_FIGHTERS)
	copy.aa_guns = clampi(_int_param(params, "aa_guns", aa_guns), 0, copy.map().aa_positions.size())
	var level: int = _int_param(params, "difficulty", difficulty)
	copy.difficulty = (level if Difficulty.is_valid(level) else Difficulty.Level.PILOT) as Difficulty.Level
	var autopilot: Variant = params.get("autopilot", player_autopilot)
	copy.player_autopilot = autopilot is bool and autopilot
	return copy


static func _int_param(params: Dictionary, key: String, fallback: int) -> int:
	var value: Variant = params.get(key, fallback)
	if value is int:
		return value
	if value is float:
		var number: float = value
		return roundi(number)
	if value is String:
		var text: String = value
		return text.to_int() if text.is_valid_int() else fallback
	return fallback
