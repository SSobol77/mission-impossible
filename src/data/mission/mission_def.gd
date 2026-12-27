# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## One mission (docs/05-campaign-missions.md §4): `content/missions/<id>/mission.tres` + map scene.
##
## `validate()` checks the definition on its own: field ranges, unique ids, rule 1 (exactly one
## primary, 0..2 secondary, one bonus objective), rule 3 (triggers and objectives reference existing
## objectives / spawn groups) and rule 4 (allowed aircraft, non-zero seed). Rule 2 (markers exist in
## the map) needs the map's marker ids: `validate_markers(ids)` (used by tools/validate_content.gd,
## M3-05, once maps carry markers, M3-02). Rule 5 (translation keys) is checked by the validator.
class_name MissionDef
extends Resource

const MAX_SECONDARY: int = 2
## Required steps of a multi-stage mission (M7-05 finale), in list order.
const MAX_STAGES: int = 4

@export_group("Identity")
@export var id: StringName = &""
@export var title_key: StringName = &""
@export var briefing_key: StringName = &""
@export var map_scene: PackedScene
## Seeds `Rng` at mission start (deterministic replays); must not be 0.
@export var mission_seed: int = 0

@export_group("Player")
## Aircraft the mission recommends, best first. The player may still fly any aircraft they own (M8-30).
@export var allowed_aircraft: Array[AircraftDef] = []
@export var recommended_role: AircraftDef.Role = AircraftDef.Role.FIGHTER
## Reserve aircraft after the first one.
@export_range(0, 9) var player_lives: int = 1
## Allied AI wingmen flying the player's aircraft type (M4-06), 0..2, flown with `wingman_profile`.
@export_range(0, 2) var wingmen: int = 0
@export var wingman_profile: AiProfileDef
## 0 = no limit.
@export_range(0.0, 7200.0, 1.0, "suffix:s") var time_limit_s: float = 0.0
## Hangar stop (M7-05 finale): an area marker over a friendly airfield; empty = no aircraft swap.
## The player lands by staying in the LOW band inside it for `swap_land_s`, then may switch to
## another allowed aircraft (full HP and loadout) through the hangar overlay and take off again.
@export var swap_area_marker: StringName = &""
@export_range(0.5, 30.0, 0.5, "suffix:s") var swap_land_s: float = 3.0

@export_group("Content")
@export var objectives: Array[ObjectiveDef] = []
@export var triggers: Array[TriggerDef] = []
@export var spawn_groups: Array[SpawnGroupDef] = []
@export var rewards: RewardDef
## Optional lane ground battle (M4-04) on the lanes `ground_lanes` (LanePath3D marker ids).
@export var ground_battle: GroundBattleDef
@export var ground_lanes: Array[StringName] = []

@export_group("Environment")
## Weather at mission start (M7-02); null = calm air, the map's own lighting and full visibility.
## SetWeather trigger actions change it during the mission.
@export var weather: WeatherDef
## Adaptive music track (M7-06); null = the music library's default mission track.
@export var music: MusicTrackDef


## True when an objective needs photographs.
func needs_camera() -> bool:
	for o: ObjectiveDef in objectives:
		if o is ReconTargetsDef and (o as ReconTargetsDef).requires_camera:
			return true
	return false


## True when the primary objective is to shoot down aircraft or drones: a bomber needs a forward gun for it.
func needs_air_kills() -> bool:
	for o: ObjectiveDef in objectives_with_role(ObjectiveDef.Role.PRIMARY):
		var groups: Array[StringName] = []
		if o is DestroyTargetsDef:
			groups = (o as DestroyTargetsDef).target_groups()
		elif o is TutorialDef:
			groups = (o as TutorialDef).referenced_groups()
		for id: StringName in groups:
			var group: SpawnGroupDef = spawn_group(id)
			if group != null and group.is_aircraft():
				return true
	return false


func objective(objective_id: StringName) -> ObjectiveDef:
	for o: ObjectiveDef in objectives:
		if o != null and o.id == objective_id:
			return o
	return null


func spawn_group(group_id: StringName) -> SpawnGroupDef:
	for g: SpawnGroupDef in spawn_groups:
		if g != null and g.id == group_id:
			return g
	return null


func trigger(trigger_id: StringName) -> TriggerDef:
	for t: TriggerDef in triggers:
		if t != null and t.id == trigger_id:
			return t
	return null


func objectives_with_role(role: ObjectiveDef.Role) -> Array[ObjectiveDef]:
	var out: Array[ObjectiveDef] = []
	for o: ObjectiveDef in objectives:
		if o != null and o.role == role:
			out.append(o)
	return out


func primary_objective() -> ObjectiveDef:
	var primaries: Array[ObjectiveDef] = objectives_with_role(ObjectiveDef.Role.PRIMARY)
	return primaries[0] if primaries.size() == 1 else null


## Every marker id referenced by objectives, triggers and spawn groups (sorted, unique).
func referenced_markers() -> Array[StringName]:
	var found: Dictionary[StringName, bool] = {}
	for o: ObjectiveDef in objectives:
		if o != null:
			for m: StringName in o.referenced_markers():
				found[m] = true
	for t: TriggerDef in triggers:
		if t != null:
			for m: StringName in t.referenced_markers():
				found[m] = true
	for g: SpawnGroupDef in spawn_groups:
		if g != null:
			for m: StringName in g.referenced_markers():
				found[m] = true
	if ground_battle != null:
		for m: StringName in ground_lanes:
			found[m] = true
	if swap_area_marker != &"":
		found[swap_area_marker] = true
	var out: Array[StringName] = []
	out.assign(found.keys())
	out.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return out


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	_validate_identity(errors)
	_validate_objectives(errors)
	_validate_groups(errors)
	_validate_triggers(errors)
	if ground_battle != null:
		errors.append_array(ground_battle.validate())
		if ground_lanes.is_empty():
			errors.append("ground_battle needs at least one lane id in ground_lanes")
	for objective: ObjectiveDef in objectives:
		if objective is HoldPointDef and ground_battle == null:
			errors.append("HoldPoint '%s' needs ground_battle" % objective.id)
	if weather != null:
		errors.append_array(weather.validate())
	if music != null:
		errors.append_array(music.validate())
	if rewards == null:
		errors.append("rewards must be set")
	else:
		errors.append_array(rewards.validate())
	return errors


## Rule 2: every referenced marker exists among `marker_ids` of the map scene.
func validate_markers(marker_ids: Array[StringName]) -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	for m: StringName in referenced_markers():
		if not marker_ids.has(m):
			errors.append("marker '%s' is referenced but missing in the map" % m)
	return errors


func _validate_identity(errors: PackedStringArray) -> void:
	if id == &"":
		errors.append("id must not be empty")
	if title_key == &"" or briefing_key == &"":
		errors.append("title_key and briefing_key must not be empty")
	if map_scene == null:
		errors.append("map_scene must be set")
	if mission_seed == 0:
		errors.append("mission_seed must not be 0 (rule 4)")
	if allowed_aircraft.is_empty():
		errors.append("allowed_aircraft must not be empty (rule 4)")
	for def: AircraftDef in allowed_aircraft:
		if def == null:
			errors.append("allowed_aircraft has an empty slot")
		elif def.team != Team.Faction.BLUE:
			errors.append("allowed aircraft '%s' is not Blue" % def.id)
	if wingmen < 0 or wingmen > 2:
		errors.append("wingmen must be 0..2 (got %d)" % wingmen)
	if wingmen > 0 and wingman_profile == null:
		errors.append("wingmen need a wingman_profile")
	if player_lives < 0 or time_limit_s < 0.0:
		errors.append("player_lives and time_limit_s must be >= 0")
	if swap_area_marker != &"" and allowed_aircraft.size() < 2:
		errors.append("an aircraft swap (swap_area_marker) needs at least two allowed aircraft")
	if swap_land_s <= 0.0:
		errors.append("swap_land_s must be > 0")


func _validate_objectives(errors: PackedStringArray) -> void:
	var ids: Dictionary[StringName, bool] = {}
	for o: ObjectiveDef in objectives:
		if o == null:
			errors.append("objectives has an empty slot")
			continue
		if ids.has(o.id):
			errors.append("duplicate objective id '%s'" % o.id)
		ids[o.id] = true
		errors.append_array(o.validate())
		for g: StringName in o.referenced_groups():
			if spawn_group(g) == null:
				errors.append("objective '%s' references missing spawn group '%s' (rule 3)" % [o.id, g])
	var primaries: int = objectives_with_role(ObjectiveDef.Role.PRIMARY).size()
	var secondaries: int = objectives_with_role(ObjectiveDef.Role.SECONDARY).size()
	var bonuses: int = objectives_with_role(ObjectiveDef.Role.BONUS).size()
	if primaries != 1:
		errors.append("exactly one primary objective required (got %d) (rule 1)" % primaries)
	if secondaries > MAX_SECONDARY:
		errors.append("at most %d secondary objectives (got %d) (rule 1)" % [MAX_SECONDARY, secondaries])
	if bonuses != 1:
		errors.append("exactly one bonus objective required (got %d) (rule 1)" % bonuses)
	var stages: Array[ObjectiveDef] = objectives_with_role(ObjectiveDef.Role.STAGE)
	if stages.size() > MAX_STAGES:
		errors.append("at most %d stage objectives (got %d)" % [MAX_STAGES, stages.size()])
	var primary: ObjectiveDef = primary_objective()
	if primary != null and not primary.active_at_start and stages.is_empty():
		errors.append("the primary objective must be active at start (unless stages lead to it)")
	if not stages.is_empty() and not stages[0].active_at_start:
		errors.append("the first stage objective must be active at start")


func _validate_groups(errors: PackedStringArray) -> void:
	var ids: Dictionary[StringName, bool] = {}
	for g: SpawnGroupDef in spawn_groups:
		if g == null:
			errors.append("spawn_groups has an empty slot")
			continue
		if ids.has(g.id):
			errors.append("duplicate spawn group id '%s'" % g.id)
		ids[g.id] = true
		errors.append_array(g.validate())
		if g.hunts_group != &"" and spawn_group(g.hunts_group) == null:
			errors.append("spawn group '%s': unknown hunts_group '%s'" % [g.id, g.hunts_group])


func _validate_triggers(errors: PackedStringArray) -> void:
	var ids: Dictionary[StringName, bool] = {}
	for t: TriggerDef in triggers:
		if t == null:
			errors.append("triggers has an empty slot")
			continue
		if ids.has(t.id):
			errors.append("duplicate trigger id '%s'" % t.id)
		ids[t.id] = true
		errors.append_array(t.validate())
		for o: StringName in t.referenced_objectives():
			if objective(o) == null:
				errors.append("trigger '%s' references missing objective '%s' (rule 3)" % [t.id, o])
		for g: StringName in t.referenced_groups():
			if spawn_group(g) == null:
				errors.append("trigger '%s' references missing spawn group '%s' (rule 3)" % [t.id, g])
