# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Spawns mission units from `SpawnGroupDef`s with pooled instances (M3-04, docs/03-architecture.md §4.4).
##
## Contract:
## - `prewarm()` instantiates every unit a mission can need at load time (pool per unit def, sized
##   by the sum of group counts). Parked instances are hidden, not processed, silent and not
##   registered as targets. Combat session and CombatFx watch each instance once, at creation.
## - `request(group)` schedules a group: first unit after `delay_s`, then one every `interval_s`
##   (0 = all at once, spread on the spawn marker's slots). Units due at request time spawn
##   immediately, so `spawn_at_start` groups exist after `MissionDirector.start()`.
## - `advance(delta)` runs in `_physics_process` (gameplay time). It spawns due units and returns
##   destroyed aircraft to their pool after `wreck_time_s`. Destroyed ground units stay as rubble.
## - An empty pool instantiates a new instance (counted in `pool_misses`, warned): content that
##   triggers this needs a larger prewarm, because instantiation in combat costs frame time.
## - Counting: `group_spawned` counts every unit ever spawned for a group; alive counts include only
##   active, living units. Units count for the marker they were spawned at.
class_name Spawner
extends Node

signal unit_spawned(unit: Node3D, group_id: StringName)
signal unit_despawned(unit: Node3D, group_id: StringName)
## All units of one request have spawned.
signal group_finished(group_id: StringName)

## Before aircraft (0) and AA guns (50): units spawned this tick move in the same tick.
const PHYSICS_PRIORITY: int = -10
const AIRCRAFT_SCENE: PackedScene = preload("res://src/flight/aircraft.tscn")
const AA_SCENE: PackedScene = preload("res://src/combat/aa_gun.tscn")
const SAM_SCENE: PackedScene = preload("res://src/combat/sam_site.tscn")
const RADAR_SCENE: PackedScene = preload("res://src/combat/radar_station.tscn")
const STRUCTURE_SCENE: PackedScene = preload("res://src/combat/structure_site.tscn")
const CONVOY_SCENE: PackedScene = preload("res://src/combat/convoy_vehicle.tscn")

## Seconds a destroyed aircraft stays (explosion, debris) before it returns to its pool.
@export_range(0.0, 30.0, 0.5, "suffix:s") var wreck_time_s: float = 4.0

## Parent of all pooled instances (the mission scene's unit layer).
var unit_parent: Node3D
var projectile_pool: ProjectilePool
var missile_pool: MissilePool
## Optional: AI bombers release into it.
var bomb_pool: BombPool
## Optional: deaths are reported as kills.
var combat_session: CombatSession
## Optional: explosions, damage smoke and flak sounds.
var combat_fx: CombatFx
## Optional flight bounds of spawned aircraft.
var bounds: MissionBoundsDef
## Lowest flight heights of a map with hills; null on flat maps.
var terrain: TerrainFloorDef
## Optional: ground units are added, so that pilots can hit them (M8-36).
var obstacles: ObstacleField
## The drivable ground of the map, so that vehicles stand on it (M8-65); read from the map by `setup_markers`.
var surface: GroundSurface
var difficulty: Difficulty.Level = Difficulty.Level.PILOT
## AI patrol centre of spawned aircraft; Vector2.INF = their spawn position.
var ai_patrol_center: Vector2 = Vector2.INF
## Gameplay seconds since setup.
var time_s: float = 0.0
## Instances created after prewarm because a pool was empty.
var pool_misses: int = 0
var instances_created: int = 0

var _markers: Dictionary[StringName, Node] = {}
## Ground along the lanes that convoys use, by marker id.
var _beds: Dictionary[StringName, LaneBed] = {}
## "group|area" -> units that have entered (group_entered_area).
var _entered_count: Dictionary[String, int] = {}
## Unit def -> parked instances (Node3D).
var _pools: Dictionary[Resource, Array] = {}
## Unit def -> instances ever created (parked + active).
var _pool_size: Dictionary[Resource, int] = {}
var _units: Array[SpawnedUnit] = []
var _by_node: Dictionary[Node3D, SpawnedUnit] = {}
var _requests: Array[SpawnRequest] = []
var _group_spawned: Dictionary[StringName, int] = {}
var _marker_total: Dictionary[StringName, int] = {}


## One active unit and the bookkeeping the mission queries need.
class SpawnedUnit:
	extends RefCounted
	var node: Node3D
	var health: Health
	var target: CombatTarget
	var def: Resource
	var group_id: StringName
	var marker_id: StringName
	## Area markers this unit has been inside (for `group_entered_area`).
	var entered: Dictionary[StringName, bool] = {}
	var team: Team.Faction
	var is_aircraft: bool
	var dead_time: float = 0.0

	func is_alive() -> bool:
		return not health.is_dead()

	func ground_position() -> Vector2:
		return target.ground_pos


## A scheduled group: next unit index and the time it is due.
class SpawnRequest:
	extends RefCounted
	var group: SpawnGroupDef
	var next_index: int = 0
	var next_time: float = 0.0


func _init() -> void:
	process_physics_priority = PHYSICS_PRIORITY


func _physics_process(delta: float) -> void:
	advance(delta)


## Uses the markers under `map_root` (MapMarkers ids).
func setup_markers(map_root: Node) -> void:
	_markers = MapMarkers.by_id(map_root)
	surface = GroundSurface.of(map_root)


func set_markers(markers: Dictionary[StringName, Node]) -> void:
	_markers = markers


## The markers in use, to add some while the mission runs (`WideForces`).
func markers() -> Dictionary[StringName, Node]:
	return _markers


## Drops what is still due of all groups whose id begins with `prefix`.
func cancel(prefix: String) -> void:
	_requests.assign(
		_requests.filter(func(req: SpawnRequest) -> bool: return not String(req.group.id).begins_with(prefix))
	)
	for id: StringName in _beds.keys():
		if String(id).begins_with(prefix):
			_beds.erase(id)


func marker(marker_id: StringName) -> Node:
	return _markers.get(marker_id, null)


## Instances needed per unit def: the sum of the counts of all groups using it.
static func pool_sizes(groups: Array[SpawnGroupDef]) -> Dictionary[Resource, int]:
	var sizes: Dictionary[Resource, int] = {}
	for group: SpawnGroupDef in groups:
		if group.unit != null:
			sizes[group.unit] = sizes.get(group.unit, 0) + group.count
	return sizes


## Creates parked instances until each def's pool can serve all `groups` at once (load time only).
func prewarm(groups: Array[SpawnGroupDef]) -> void:
	var sizes: Dictionary[Resource, int] = pool_sizes(groups)
	for def: Resource in sizes:
		while _pool_size.get(def, 0) < sizes[def]:
			var node: Node3D = _create(def)
			if node == null:
				break
			_park(def, node)


func prewarm_mission(mission: MissionDef) -> void:
	prewarm(mission.spawn_groups)
	for group: SpawnGroupDef in mission.spawn_groups:
		if _is_vehicle(group.unit):
			_bed_of(group)


## One parked instance per unit def (outside the tree), for `RenderWarmup`.
func parked_samples() -> Array[Node]:
	var samples: Array[Node] = []
	for def: Resource in _pools:
		if not _pools[def].is_empty():
			samples.append(_pools[def].back())
	return samples


## Schedules `group`; false (and an error) when the group or its marker is invalid.
func request(group: SpawnGroupDef) -> bool:
	var errors: PackedStringArray = group.validate()
	if not _markers.has(group.spawn_marker):
		errors.append("spawn group '%s': marker '%s' not on the map" % [group.id, group.spawn_marker])
	if not _supports(group.unit):
		errors.append("spawn group '%s': unit kind is not spawnable yet" % group.id)
	elif _is_vehicle(group.unit) and not marker(group.patrol_marker) is LanePath3D:
		errors.append("spawn group '%s': vehicles need a lane as patrol_marker" % group.id)
	if not errors.is_empty():
		push_error("Spawner: %s" % ", ".join(errors))
		return false
	var req: SpawnRequest = SpawnRequest.new()
	req.group = group
	req.next_time = time_s + group.delay_s
	_requests.append(req)
	EventLog.record(&"mission", {"event": "spawn_request", "group": group.id, "count": group.count})
	_pump(req)
	if req.next_index >= group.count:
		_requests.erase(req)
	return true


## One gameplay tick: due spawns, then wrecks back to the pool.
func advance(delta: float) -> void:
	time_s += delta
	var finished: Array[SpawnRequest] = []
	for req: SpawnRequest in _requests:
		_pump(req)
		if req.next_index >= req.group.count:
			finished.append(req)
	for req: SpawnRequest in finished:
		_requests.erase(req)
	var wrecks: Array[SpawnedUnit] = []
	for unit: SpawnedUnit in _units:
		if unit.is_aircraft and not unit.is_alive():
			unit.dead_time += delta
			if unit.dead_time >= wreck_time_s:
				wrecks.append(unit)
	for unit: SpawnedUnit in wrecks:
		despawn(unit.node)


## Returns an active unit to its pool (no-op for unknown nodes). Counts already spawned remain.
func despawn(node: Node3D) -> void:
	var unit: SpawnedUnit = _by_node.get(node, null)
	if unit == null:
		return
	_units.erase(unit)
	_by_node.erase(node)
	if projectile_pool != null:
		projectile_pool.unregister_target(unit.target)
	_park(unit.def, node)
	unit_despawned.emit(node, unit.group_id)


## Despawns everything and forgets requests and counts (mission restart).
func clear() -> void:
	for unit: SpawnedUnit in _units.duplicate():
		despawn(unit.node)
	_requests.clear()
	_group_spawned.clear()
	_marker_total.clear()
	_entered_count.clear()
	time_s = 0.0


# --- Queries (MissionWorld) ---


func group_spawned(group_id: StringName) -> int:
	return _group_spawned.get(group_id, 0)


func group_alive(group_id: StringName) -> int:
	var count: int = 0
	for unit: SpawnedUnit in _units:
		if unit.group_id == group_id and unit.is_alive():
			count += 1
	return count


func group_alive_in_area(group_id: StringName, area_id: StringName) -> int:
	var area: Node = marker(area_id)
	var count: int = 0
	for unit: SpawnedUnit in _units:
		if unit.group_id == group_id and unit.is_alive() and MapMarkers.area_contains(area, unit.ground_position()):
			count += 1
	return count


## Distinct units of a group that have ever been inside an area (alive when they entered), counted
## at the moments this is queried: the director queries every tick. Units keep counting after death.
func group_entered_area(group_id: StringName, area_id: StringName) -> int:
	var key: String = "%s|%s" % [group_id, area_id]
	var area: Node = marker(area_id)
	for unit: SpawnedUnit in _units:
		if unit.group_id != group_id or unit.entered.has(area_id) or not unit.is_alive():
			continue
		if MapMarkers.area_contains(area, unit.ground_position()):
			unit.entered[area_id] = true
			var before: int = _entered_count.get(key, 0)
			_entered_count[key] = before + 1
	var count: int = _entered_count.get(key, 0)
	return count


func marker_units_total(marker_id: StringName) -> int:
	return _marker_total.get(marker_id, 0)


func marker_units_alive(marker_id: StringName) -> int:
	var count: int = 0
	for unit: SpawnedUnit in _units:
		if unit.marker_id == marker_id and unit.is_alive():
			count += 1
	return count


## Living spawned units of `team` (of `group_id` only when not empty).
func team_alive(team: Team.Faction, group_id: StringName = &"") -> int:
	var count: int = 0
	for unit: SpawnedUnit in _units:
		if unit.team == team and unit.is_alive() and (group_id == &"" or unit.group_id == group_id):
			count += 1
	return count


## Living spawned units inside an area marker; `team` < 0 = any team.
func units_in_area(area_id: StringName, team: int = -1) -> int:
	var area: Node = marker(area_id)
	var count: int = 0
	for unit: SpawnedUnit in _units:
		if team >= 0 and unit.team != team:
			continue
		if unit.is_alive() and MapMarkers.area_contains(area, unit.ground_position()):
			count += 1
	return count


## Distance from `point` to the nearest living spawned unit that is not on `team` (INF if none).
func nearest_enemy_distance(team: Team.Faction, point: Vector2) -> float:
	var best_sq: float = INF
	for unit: SpawnedUnit in _units:
		if unit.team == team or not unit.is_alive():
			continue
		best_sq = minf(best_sq, unit.ground_position().distance_squared_to(point))
	return sqrt(best_sq) if best_sq < INF else INF


func active_units() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for unit: SpawnedUnit in _units:
		out.append(unit.node)
	return out


func active_count() -> int:
	return _units.size()


func group_of(node: Node3D) -> StringName:
	var unit: SpawnedUnit = _by_node.get(node, null)
	return unit.group_id if unit != null else &""


## Spawn marker at which `node` was spawned (&"" = not spawned here).
func marker_of(node: Node3D) -> StringName:
	var unit: SpawnedUnit = _by_node.get(node, null)
	return unit.marker_id if unit != null else &""


func pooled_count(def: Resource) -> int:
	var free: Array = _pools.get(def, [])
	return free.size()


func pending_requests() -> int:
	return _requests.size()


# --- Internals ---


func _pump(req: SpawnRequest) -> void:
	var group: SpawnGroupDef = req.group
	while req.next_index < group.count and time_s + 1e-6 >= req.next_time:
		_spawn_one(group, req.next_index)
		req.next_index += 1
		req.next_time += group.interval_s
	if req.next_index >= group.count:
		group_finished.emit(group.id)


func _spawn_one(group: SpawnGroupDef, index: int) -> void:
	var node: Node3D = _take(group.unit)
	if node == null:
		return
	var at: Node3D = marker(group.spawn_marker) as Node3D
	var ground_pos: Vector2 = Vector2(at.global_position.x, at.global_position.z)
	var heading: float = MapMarkers.heading_of(at)
	var band: AltitudeBand.Band = AltitudeBand.Band.MID
	var spawn_marker: SpawnMarker3D = at as SpawnMarker3D
	if spawn_marker != null:
		ground_pos = spawn_marker.slot_position(index, group.count)
		band = spawn_marker.band
	var unit: SpawnedUnit = SpawnedUnit.new()
	unit.node = node
	unit.def = group.unit
	unit.group_id = group.id
	unit.marker_id = group.spawn_marker
	unit.team = group.team
	var aircraft: Aircraft = node as Aircraft
	if aircraft != null:
		_activate_aircraft(aircraft, group, index, ground_pos, heading, band)
		unit.is_aircraft = true
		unit.health = aircraft.health
		unit.target = aircraft.combat_target
	else:
		var site: GroundSite = node as GroundSite
		site.activate(Vector3(ground_pos.x, _ground_height(at, ground_pos), ground_pos.y), heading)
		var vehicle: ConvoyVehicle = site as ConvoyVehicle
		if vehicle != null:
			vehicle.follow(marker(group.patrol_marker) as LanePath3D, _bed_of(group))
		unit.health = site.health
		unit.target = site.combat_target
	if projectile_pool != null:
		projectile_pool.register_target(unit.target)
	_units.append(unit)
	_by_node[node] = unit
	_group_spawned[group.id] = group_spawned(group.id) + 1
	_marker_total[group.spawn_marker] = marker_units_total(group.spawn_marker) + 1
	unit_spawned.emit(node, group.id)


## Ground under the lane of a convoy; null for boats, which stay at the height of the lane.
func _bed_of(group: SpawnGroupDef) -> LaneBed:
	var lane: LanePath3D = marker(group.patrol_marker) as LanePath3D
	if lane == null or (group.unit as GroundUnitDef).floats:
		return null
	if not _beds.has(group.patrol_marker):
		_beds[group.patrol_marker] = surface.bed_along(lane.world_points()) if surface != null else null
	return _beds[group.patrol_marker]


## Units of one marker stand apart: on a map with hills each has its own ground height.
func _ground_height(at: Node3D, ground_pos: Vector2) -> float:
	var hills: TerrainFloorDef = projectile_pool.relief if projectile_pool != null else null
	if hills == null or not hills.applies_at(ground_pos.x, ground_pos.y):
		return at.global_position.y
	return projectile_pool.relief.height_at(ground_pos.x, ground_pos.y)


func _activate_aircraft(
	aircraft: Aircraft, group: SpawnGroupDef, index: int, ground_pos: Vector2, heading: float, band: int
) -> void:
	aircraft.activate(ground_pos, heading, band)
	var drone: DroneDef = aircraft.definition.drone
	if drone != null and drone.kind == DroneDef.Kind.HORNET:
		# Kamikaze drones (M4-11) fly a cheap pursuit pilot instead of the full AI.
		var hornet_patrol: Node3D = marker(group.patrol_marker) as Node3D if group.patrol_marker != &"" else null
		var centre: Vector2 = ground_pos
		if hornet_patrol != null:
			centre = Vector2(hornet_patrol.global_position.x, hornet_patrol.global_position.z)
		elif ai_patrol_center != Vector2.INF:
			centre = ai_patrol_center
		aircraft.input_source = DroneInputSource.new(aircraft, centre)
		return
	var stream: RandomNumberGenerator = Rng.stream(StringName("spawn_%s_%d" % [group.id, index]))
	var ai: AiInputSource = AiInputSource.new(aircraft, group.ai_profile, stream)
	var patrol: Node3D = marker(group.patrol_marker) as Node3D if group.patrol_marker != &"" else null
	if patrol != null:
		ai.set_patrol_area(Vector2(patrol.global_position.x, patrol.global_position.z))
	else:
		ai.set_patrol_area(ground_pos if ai_patrol_center == Vector2.INF else ai_patrol_center)
	if group.hunts_group != &"":
		ai.prey_provider = living_targets.bind(group.hunts_group)
	aircraft.input_source = ai


## Hit-test records of the living units of a group, in the order they appeared.
func living_targets(group_id: StringName) -> Array[CombatTarget]:
	var out: Array[CombatTarget] = []
	for unit: SpawnedUnit in _units:
		if unit.group_id == group_id and not unit.health.is_dead():
			out.append(unit.target)
	return out


func _take(def: Resource) -> Node3D:
	var free: Array = _pools.get(def, [])
	if not free.is_empty():
		var node: Node3D = free.pop_back()
		return node
	pool_misses += 1
	push_warning("Spawner: pool for '%s' is empty; instantiating in play (prewarm too small)" % _def_id(def))
	return _create(def)


func _park(def: Resource, node: Node3D) -> void:
	var aircraft: Aircraft = node as Aircraft
	if aircraft != null:
		aircraft.deactivate()
	else:
		(node as GroundSite).deactivate()
	if not _pools.has(def):
		_pools[def] = []
	_pools[def].append(node)


func _create(def: Resource) -> Node3D:
	assert(unit_parent != null, "Spawner needs unit_parent")
	var node: Node3D = null
	if def is AircraftDef:
		node = _create_aircraft(def as AircraftDef)
	elif _supports(def):
		node = _create_ground(def as GroundUnitDef)
	else:
		push_error("Spawner: cannot instantiate '%s'" % _def_id(def))
		return null
	instances_created += 1
	_pool_size[def] = _pool_size.get(def, 0) + 1
	return node


func _create_aircraft(def: AircraftDef) -> Aircraft:
	var aircraft: Aircraft = AIRCRAFT_SCENE.instantiate()
	aircraft.definition = AiTuningDef.enemy(def) if def.team == Team.Faction.RED else def
	aircraft.mission_bounds = bounds
	aircraft.name = "%s_%d" % [def.id, instances_created]
	unit_parent.add_child(aircraft)
	aircraft.flight.terrain = terrain
	aircraft.projectile_pool = projectile_pool
	aircraft.missile_pool = missile_pool
	aircraft.bomb_pool = bomb_pool
	if combat_session != null:
		combat_session.register_unit(aircraft, aircraft.health)
	if combat_fx != null:
		combat_fx.watch_aircraft(aircraft)
	return aircraft


func _create_ground(def: GroundUnitDef) -> GroundSite:
	var scene: PackedScene = AA_SCENE
	if def.kind == GroundUnitDef.Kind.SAM:
		scene = SAM_SCENE
	elif def.kind == GroundUnitDef.Kind.RADAR:
		scene = RADAR_SCENE
	elif def.kind == GroundUnitDef.Kind.STRUCTURE:
		scene = STRUCTURE_SCENE
	elif _is_vehicle(def):
		scene = CONVOY_SCENE
	var site: GroundSite = scene.instantiate()
	site.definition = def
	site.difficulty = difficulty
	site.look = _pool_size.get(def, 0)
	site.surface = surface
	site.name = "%s_%d" % [def.id, instances_created]
	unit_parent.add_child(site)
	site.projectile_pool = projectile_pool
	site.missile_pool = missile_pool
	if combat_session != null:
		combat_session.register_unit(site, site.health)
	if combat_fx != null:
		combat_fx.watch_ground_unit(site)
	if obstacles != null and not _is_vehicle(def):
		obstacles.add_site(site)
	return site


## Unit kinds with a runtime scene: aircraft, static ground sites (AA gun, SAM site, radar station,
## structure) and convoy vehicles (tank, truck: M7-03, they drive the group's `patrol_marker` lane).
## Tanks and trucks of the lane ground battle (GroundBattle) are simulated there, not spawned here.
static func _supports(def: Resource) -> bool:
	if def is AircraftDef:
		return true
	if not def is GroundUnitDef:
		return false
	var kind: GroundUnitDef.Kind = (def as GroundUnitDef).kind
	return (
		kind == GroundUnitDef.Kind.AA_GUN
		or kind == GroundUnitDef.Kind.SAM
		or kind == GroundUnitDef.Kind.RADAR
		or kind == GroundUnitDef.Kind.STRUCTURE
		or kind == GroundUnitDef.Kind.TRUCK
		or kind == GroundUnitDef.Kind.TANK
	)


static func _is_vehicle(def: Resource) -> bool:
	var ground: GroundUnitDef = def as GroundUnitDef
	return ground != null and (ground.kind == GroundUnitDef.Kind.TRUCK or ground.kind == GroundUnitDef.Kind.TANK)


static func _def_id(def: Resource) -> String:
	var id: Variant = def.get(&"id") if def != null else null
	return str(id) if id != null else "<null>"
