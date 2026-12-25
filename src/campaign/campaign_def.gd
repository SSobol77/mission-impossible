# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## The campaign as data (docs/05-campaign-missions.md §1, M5-04): acts, the 12 map sectors and the
## mission nodes with their prerequisites. Progress lives in `CampaignState`; this resource only
## answers questions about it (mission status, sector owners, the front line).
class_name CampaignDef
extends Resource

enum Status { LOCKED, AVAILABLE, COMPLETED }

const SECTOR_COUNT: int = 12
const BLUE: String = "blue"
const RED: String = "red"
## Two points closer than this (map space) are the same corner.
const POINT_EPSILON: float = 0.0001

@export var acts: Array[CampaignActDef] = []
@export var sectors: Array[CampaignSectorDef] = []
@export var missions: Array[CampaignMissionDef] = []


func mission(id: StringName) -> CampaignMissionDef:
	for node: CampaignMissionDef in missions:
		if node.id == id:
			return node
	return null


func sector(id: StringName) -> CampaignSectorDef:
	for def: CampaignSectorDef in sectors:
		if def.id == id:
			return def
	return null


func act(number: int) -> CampaignActDef:
	for def: CampaignActDef in acts:
		if def.number == number:
			return def
	return null


## The act whose finale is `mission_id`, or null.
func act_finished_by(mission_id: StringName) -> CampaignActDef:
	if mission_id == &"":
		return null
	for def: CampaignActDef in acts:
		if def != null and def.finale == mission_id:
			return def
	return null


static func completed(id: StringName, state: CampaignState) -> bool:
	var stars: int = state.stars.get(String(id), 0)
	return stars > 0


## Completed when the mission has at least one star; available when every prerequisite is completed.
func status(id: StringName, state: CampaignState) -> Status:
	var node: CampaignMissionDef = mission(id)
	if node == null:
		return Status.LOCKED
	if completed(id, state):
		return Status.COMPLETED
	for required: StringName in node.requires:
		if not completed(required, state):
			return Status.LOCKED
	return Status.AVAILABLE


## Missions in definition order that can be flown now (available or completed for replay).
func playable(state: CampaignState) -> Array[CampaignMissionDef]:
	var out: Array[CampaignMissionDef] = []
	for node: CampaignMissionDef in missions:
		if status(node.id, state) != Status.LOCKED:
			out.append(node)
	return out


## The mission the player most likely wants next: the first available one of the story, then an open side
## mission, else the last completed one of the story.
func next_mission(state: CampaignState) -> CampaignMissionDef:
	var story: CampaignMissionDef = _next_in_story(state)
	if story != null and status(story.id, state) == Status.AVAILABLE:
		return story
	for node: CampaignMissionDef in missions:
		if node.optional and status(node.id, state) == Status.AVAILABLE:
			return node
	return story


## Act of the next story mission (1 when the campaign has not started).
func current_act(state: CampaignState) -> int:
	var node: CampaignMissionDef = _next_in_story(state)
	return node.act if node != null else 1


## First available mission of the story, else the last completed one.
func _next_in_story(state: CampaignState) -> CampaignMissionDef:
	var fallback: CampaignMissionDef = null
	for node: CampaignMissionDef in missions:
		if node.optional:
			continue
		var current: Status = status(node.id, state)
		if current == Status.AVAILABLE:
			return node
		if current == Status.COMPLETED:
			fallback = node
	return fallback


## "blue" or "red" for every sector id: saved ownership wins over the initial owner.
func owners(state: CampaignState) -> Dictionary:
	var out: Dictionary = {}
	for def: CampaignSectorDef in sectors:
		var saved: Variant = state.sectors.get(String(def.id))
		if saved is String and str(saved) in [BLUE, RED]:
			out[def.id] = str(saved)
		else:
			out[def.id] = BLUE if def.initial_owner == Team.Faction.BLUE else RED
	return out


## Polygon edges shared by two sectors of different owners: the front line, as point pairs.
## `owner_of` maps sector id -> "blue"/"red" (see `owners`).
func front_edges(owner_of: Dictionary) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for i: int in sectors.size():
		for j: int in range(i + 1, sectors.size()):
			var a: CampaignSectorDef = sectors[i]
			var b: CampaignSectorDef = sectors[j]
			if owner_of.get(a.id, RED) == owner_of.get(b.id, RED):
				continue
			out.append_array(shared_edges(a.polygon, b.polygon))
	return out


## Edges (as two-point arrays) that appear in both polygons, in either direction.
static func shared_edges(a: PackedVector2Array, b: PackedVector2Array) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for i: int in a.size():
		var a0: Vector2 = a[i]
		var a1: Vector2 = a[(i + 1) % a.size()]
		for j: int in b.size():
			var b0: Vector2 = b[j]
			var b1: Vector2 = b[(j + 1) % b.size()]
			var same: bool = _same(a0, b0) and _same(a1, b1)
			var reversed: bool = _same(a0, b1) and _same(a1, b0)
			if same or reversed:
				out.append(PackedVector2Array([a0, a1]))
				break
	return out


static func _same(p: Vector2, q: Vector2) -> bool:
	return p.distance_squared_to(q) <= POINT_EPSILON * POINT_EPSILON


## Index of the sector whose polygon contains `point` (map space), or -1.
func sector_at(point: Vector2) -> int:
	for i: int in sectors.size():
		if Geometry2D.is_point_in_polygon(point, sectors[i].polygon):
			return i
	return -1


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if sectors.size() != SECTOR_COUNT:
		errors.append("campaign: needs %d sectors, has %d" % [SECTOR_COUNT, sectors.size()])
	_validate_acts(errors)
	var sector_ids: Dictionary = {}
	for def: CampaignSectorDef in sectors:
		if def == null:
			errors.append("campaign: empty sector entry")
			continue
		errors.append_array(def.validate())
		if sector_ids.has(def.id):
			errors.append("campaign: duplicate sector id %s" % def.id)
		sector_ids[def.id] = true
	_validate_missions(errors, sector_ids)
	return errors


func _validate_acts(errors: PackedStringArray) -> void:
	if acts.is_empty():
		errors.append("campaign: needs at least one act")
	var numbers: Dictionary = {}
	for def: CampaignActDef in acts:
		if def == null:
			errors.append("campaign: empty act entry")
		elif numbers.has(def.number):
			errors.append("campaign: duplicate act %d" % def.number)
		else:
			numbers[def.number] = true
	for node: CampaignMissionDef in missions:
		if node != null and not numbers.has(node.act):
			errors.append("campaign: mission %s is in undefined act %d" % [node.id, node.act])
	for def: CampaignActDef in acts:
		if def == null or def.finale == &"":
			continue
		var finale: CampaignMissionDef = mission(def.finale)
		if finale == null or finale.act != def.number:
			errors.append("campaign: act %d finale %s is not a mission of the act" % [def.number, def.finale])


func _validate_missions(errors: PackedStringArray, sector_ids: Dictionary) -> void:
	var ids: Dictionary = {}
	for node: CampaignMissionDef in missions:
		if node == null:
			errors.append("campaign: empty mission entry")
			continue
		if node.id == &"" or ids.has(node.id):
			errors.append("campaign: mission id '%s' empty or duplicate" % node.id)
		ids[node.id] = true
		if node.position.x < 0.0 or node.position.x > 1.0 or node.position.y < 0.0 or node.position.y > 1.0:
			errors.append("campaign: mission %s node outside the map (0..1)" % node.id)
		_validate_mission_resource(node, errors, sector_ids)
	for node: CampaignMissionDef in missions:
		if node == null:
			continue
		for required: StringName in node.requires:
			if not ids.has(required):
				errors.append("campaign: mission %s requires unknown mission %s" % [node.id, required])
		_validate_story(node, errors)
	if _has_cycle():
		errors.append("campaign: mission prerequisites form a cycle")
	if not missions.is_empty() and missions[0] != null and not missions[0].requires.is_empty():
		errors.append("campaign: the first mission must have no prerequisites")


## The story never waits for a side mission.
func _validate_story(node: CampaignMissionDef, errors: PackedStringArray) -> void:
	if node.optional:
		return
	for required: StringName in node.requires:
		var before: CampaignMissionDef = mission(required)
		if before != null and before.optional:
			errors.append("campaign: story mission %s requires the side mission %s" % [node.id, required])


func _validate_mission_resource(node: CampaignMissionDef, errors: PackedStringArray, sector_ids: Dictionary) -> void:
	if not ResourceLoader.exists(node.mission_path):
		errors.append("campaign: mission %s path '%s' does not exist" % [node.id, node.mission_path])
		return
	var def: MissionDef = load(node.mission_path) as MissionDef
	if def == null:
		errors.append("campaign: mission %s path is not a MissionDef" % node.id)
		return
	if def.id != node.id:
		errors.append("campaign: node %s opens mission %s (ids must match)" % [node.id, def.id])
	if def.rewards != null:
		for flipped: StringName in def.rewards.sectors_flipped:
			if not sector_ids.has(flipped):
				errors.append("campaign: mission %s flips unknown sector %s" % [node.id, flipped])


## Depth-first search over prerequisites (grey = on the current path).
func _has_cycle() -> bool:
	var colour: Dictionary = {}
	for node: CampaignMissionDef in missions:
		if node != null and _visit(node.id, colour):
			return true
	return false


func _visit(id: StringName, colour: Dictionary) -> bool:
	var seen: int = colour.get(id, 0)
	if seen == 1:
		return true
	if seen == 2:
		return false
	colour[id] = 1
	var node: CampaignMissionDef = mission(id)
	if node != null:
		for required: StringName in node.requires:
			if _visit(required, colour):
				return true
	colour[id] = 2
	return false
