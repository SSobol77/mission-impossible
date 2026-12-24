# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Headless content validation (M3-05; docs/05-campaign-missions.md §4, docs/09-testing-qa.md).
##
## Checks every `.tres` under a directory:
## - Resources with a `validate()` method (AircraftDef, WeaponDef, GroundUnitDef, AiProfileDef,
##   AltitudeBandsDef, MissionBoundsDef, DogfightConfig, MissionDef, ...) must report no errors.
##   MissionDef covers rules 1, 3 and 4 (messages carry the rule number).
## - Rule 2: every marker a MissionDef references exists in its `map_scene` (read from the
##   PackedScene state, the map is not instantiated).
## - Rule 5: every non-empty `*_key` property reachable from the resource (sub-resources and
##   referenced content included) has a non-empty text in every language file of res://i18n (M7-08).
## - A `.tres` that fails to load is an error.
## Errors are "res://path: message". Used by `tools/validate_content.gd` and the test suite.
class_name ContentValidator
extends RefCounted

const DEFAULT_I18N_DIR: String = Localization.DEFAULT_DIR
const KEY_SUFFIX: String = "_key"

var errors: PackedStringArray = PackedStringArray()
var files_checked: int = 0
## Language tags of the loaded `<tag>.json` files, sorted.
var locales: PackedStringArray = PackedStringArray()

## key -> texts per locale (same order as `locales`).
var _texts: Dictionary[String, PackedStringArray] = {}


## Reads every language file `<dir>/<tag>.json` (format: Localization). False and an error when the
## directory has no valid language file. `tools/check_i18n.py` checks the files more strictly in CI.
func load_translations(dir: String = DEFAULT_I18N_DIR) -> bool:
	_texts.clear()
	locales = PackedStringArray()
	var files: PackedStringArray = []
	for file: String in DirAccess.get_files_at(dir):
		if file.get_extension() == "json":
			files.append(file)
	files.sort()
	var per_locale: Array[Dictionary] = []
	for file: String in files:
		var root: Dictionary = Localization.parse_file(dir.path_join(file))
		if root.is_empty():
			errors.append("%s: invalid language file (rule 5)" % dir.path_join(file))
			continue
		locales.append(str(root["locale"]))
		per_locale.append(root["strings"])
	if locales.is_empty():
		errors.append("%s: no language file <tag>.json found (rule 5)" % dir)
		return false
	for i: int in per_locale.size():
		for key: Variant in per_locale[i]:
			var name: String = str(key)
			if not _texts.has(name):
				var empty: PackedStringArray = PackedStringArray()
				empty.resize(locales.size())
				_texts[name] = empty
			var value: Variant = per_locale[i][key]
			_texts[name][i] = str(value) if value is String else ""
	return true


func has_text(key: String) -> bool:
	return _texts.has(key)


## Locales in which `key` is missing or empty (all locales when the key is unknown).
func missing_locales(key: String) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var texts: PackedStringArray = _texts.get(key, PackedStringArray())
	for i: int in locales.size():
		if i >= texts.size() or texts[i].strip_edges() == "":
			out.append(locales[i])
	return out


## Validates every `.tres` below `dir` (recursive, sorted for stable output).
func validate_dir(dir: String) -> void:
	for path: String in list_resources(dir):
		validate_file(path)


func validate_file(path: String) -> void:
	files_checked += 1
	if not ResourceLoader.exists(path):
		errors.append("%s: file does not exist" % path)
		return
	var res: Resource = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REUSE)
	if res == null:
		errors.append("%s: failed to load" % path)
		return
	for message: String in validate_resource(res):
		errors.append("%s: %s" % [path, message])


## All findings for one loaded resource (no path prefix).
func validate_resource(res: Resource) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if res.has_method(&"validate"):
		var found: Variant = res.call(&"validate")
		if found is PackedStringArray:
			var messages: PackedStringArray = found
			out.append_array(messages)
	var mission: MissionDef = res as MissionDef
	if mission != null and mission.map_scene != null:
		var ids: Array[StringName] = MapMarkers.ids_in_packed_scene(mission.map_scene)
		for message: String in mission.validate_markers(ids):
			out.append("%s (rule 2)" % message)
		_validate_map(mission, out)
	if mission != null:
		_validate_aircraft(mission, out)
	for key: StringName in collect_keys(res):
		var missing: PackedStringArray = missing_locales(str(key))
		if not missing.is_empty():
			out.append("translation key '%s' missing for locale(s) %s (rule 5)" % [key, ", ".join(missing)])
	return out


## Non-empty `*_key` values of `res` and its embedded sub-resources, sorted and unique. Resources
## saved in their own file are checked when that file is validated, not through every user.
static func collect_keys(res: Resource) -> Array[StringName]:
	var found: Dictionary[StringName, bool] = {}
	var visited: Dictionary[int, bool] = {}
	_collect(res, found, visited, true)
	var out: Array[StringName] = found.keys()
	out.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return out


static func _collect(
	res: Resource, found: Dictionary[StringName, bool], visited: Dictionary[int, bool], is_root: bool = false
) -> void:
	if res == null or visited.has(res.get_instance_id()) or res is PackedScene or res is Script:
		return
	if not is_root and res.resource_path != "" and not res.resource_path.contains("::"):
		return
	visited[res.get_instance_id()] = true
	for prop: Dictionary in res.get_property_list():
		var usage: int = prop["usage"]
		if usage & PROPERTY_USAGE_STORAGE == 0:
			continue
		var prop_name: String = prop["name"]
		var value: Variant = res.get(prop_name)
		if prop_name.ends_with(KEY_SUFFIX) and (value is StringName or value is String):
			var key: String = str(value)
			if key != "":
				found[StringName(key)] = true
		elif value is Resource:
			var child: Resource = value
			_collect(child, found, visited)
		elif value is Array:
			var items: Array = value
			for item: Variant in items:
				if item is Resource:
					var element: Resource = item
					_collect(element, found, visited)


## `.tres` files below `dir`, recursive, sorted.
static func list_resources(dir: String) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var access: DirAccess = DirAccess.open(dir)
	if access == null:
		return out
	for file: String in access.get_files():
		if file.ends_with(".tres"):
			out.append(dir.path_join(file))
	for sub: String in access.get_directories():
		out.append_array(list_resources(dir.path_join(sub)))
	out.sort()
	return out


static func _validate_map(mission: MissionDef, out: PackedStringArray) -> void:
	var markers: Dictionary[StringName, Dictionary] = {}
	var lanes: Array[PackedVector2Array] = []
	for point: Dictionary in MapMarkers.points_in_packed_scene(mission.map_scene, true):
		var id: StringName = point["id"]
		markers[id] = point
		if point["kind"] == "LanePath3D" and (mission.ground_lanes.is_empty() or id in mission.ground_lanes):
			var lane: PackedVector2Array = point["lane"]
			if lane.size() >= 2:
				lanes.append(lane)
			elif mission.ground_battle != null:
				out.append("lane '%s' has no usable curve (rule 2)" % id)
	for id: StringName in mission.ground_lanes:
		if markers.has(id) and markers[id]["kind"] != "LanePath3D":
			out.append("marker '%s' must be a LanePath3D (rule 2)" % id)
	if mission.ground_battle != null and lanes.is_empty():
		out.append("ground battle needs a usable lane (rule 2)")
	for group: SpawnGroupDef in mission.spawn_groups:
		if group != null and markers.has(group.spawn_marker) and markers[group.spawn_marker]["kind"] != "SpawnMarker3D":
			out.append("marker '%s' must be a SpawnMarker3D (rule 2)" % group.spawn_marker)
	var areas: Array[StringName] = []
	for objective: ObjectiveDef in mission.objectives:
		if objective is HoldPointDef:
			var id: StringName = (objective as HoldPointDef).capture_marker
			if not markers.has(id):
				continue
			var point: Dictionary = markers[id]
			if point["kind"] != "CapturePoint3D":
				out.append("marker '%s' must be a CapturePoint3D (rule 2)" % id)
			elif not _reachable(point, lanes):
				out.append("capture point '%s' outside selected lanes (rule 2)" % id)
		elif objective is ReachAreaDef or objective is EscortUnitDef or objective is DestroyTargetsDef:
			areas.append_array(objective.referenced_markers())
	for trigger: TriggerDef in mission.triggers:
		if trigger != null:
			areas.append_array(trigger.referenced_markers())
	for id: StringName in areas:
		if markers.has(id) and markers[id]["kind"] not in ["AreaMarker3D", "CapturePoint3D", "SpawnMarker3D"]:
			out.append("marker '%s' cannot define an area (rule 2)" % id)


static func _reachable(point: Dictionary, lanes: Array[PackedVector2Array]) -> bool:
	var center: Vector2 = point["position"]
	var radius: float = point["radius"]
	for lane: PackedVector2Array in lanes:
		for i: int in range(1, lane.size()):
			var closest: Vector2 = Geometry2D.get_closest_point_to_segment(center, lane[i - 1], lane[i])
			if center.distance_to(closest) <= radius:
				return true
	return false


static func _validate_aircraft(mission: MissionDef, out: PackedStringArray) -> void:
	for objective: ObjectiveDef in mission.objectives:
		if objective is ReconTargetsDef and (objective as ReconTargetsDef).requires_camera:
			for plane: AircraftDef in mission.allowed_aircraft:
				if plane != null and plane.special_ability_id != &"recon_camera":
					out.append("aircraft '%s' lacks the required camera" % plane.id)
		if not objective is TutorialDef:
			continue
		for step: TutorialStepDef in (objective as TutorialDef).steps:
			if step == null or step.check != TutorialStepDef.Check.DESTROY_GROUP:
				continue
			var group: SpawnGroupDef = mission.spawn_group(step.target_group)
			if group == null:
				continue
			if step.required > group.count and step.spawn_group == group.id:
				out.append("tutorial step '%s' requires more units than its group supplies" % step.id)
			if group.is_ground_unit() and not step.any_band:
				for plane: AircraftDef in mission.allowed_aircraft:
					if plane != null and not _supports_step(plane, step):
						out.append(
							"tutorial step '%s' incompatible with aircraft '%s' at required band" % [step.id, plane.id]
						)


static func _supports_step(plane: AircraftDef, step: TutorialStepDef) -> bool:
	var ids: Array[StringName] = [plane.primary_weapon_id]
	if plane.secondary_ammo > 0:
		ids.append(plane.secondary_weapon_id)
	for id: StringName in ids:
		var path: String = "res://content/weapons/%s.tres" % id
		if id == &"" or not ResourceLoader.exists(path):
			continue
		var definition: WeaponDef = load(path) as WeaponDef
		if definition != null and definition.hits_ground and definition.can_hit_band(step.band, AltitudeBand.Band.LOW):
			return true
	return false
