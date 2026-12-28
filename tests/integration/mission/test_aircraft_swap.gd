# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Hangar stop (M7-05): the swap becomes available after landing (LOW band inside the airfield area
## for `swap_land_s`), swaps the aircraft type in flight with full HP and the new loadout at the same
## place, and needs the player to leave the area before the next swap.
extends GdUnitTestSuite

const AIRCRAFT: String = "res://src/flight/aircraft.tscn"
const FIGHTER: String = "res://content/aircraft/blue_fighter_t1.tres"
const BOMBER: String = "res://content/aircraft/blue_bomber_t1.tres"
const SCOUT: String = "res://content/aircraft/blue_scout_t1.tres"
const SCOUT_T2: String = "res://content/aircraft/blue_scout_t2.tres"
const MAP: String = "res://content/missions/test_flight/map.tscn"
const DT: float = 1.0 / 60.0

var _world: FakeMissionWorld
var _player: Aircraft
var _swap: AircraftSwap
var _offers: Array[bool] = []


func before_test() -> void:
	_world = FakeMissionWorld.new()
	_world.markers[&"area_airfield"] = Vector2(100.0, 100.0)
	_world.area_radius = 200.0
	_player = (load(AIRCRAFT) as PackedScene).instantiate()
	_player.definition = load(FIGHTER)
	add_child(_player)
	auto_free(_player)
	_player.set_physics_process(false)
	_player.place(Vector2(100.0, 100.0), 1.0)
	_swap = auto_free(AircraftSwap.new())
	add_child(_swap)
	_swap.set_physics_process(false)
	_swap.setup(_mission(), _world, _player)
	_offers.clear()
	_swap.available_changed.connect(func(on: bool) -> void: _offers.append(on))


func _mission() -> MissionDef:
	var m: MissionDef = MissionDef.new()
	m.id = &"swap"
	m.title_key = &"T"
	m.briefing_key = &"B"
	m.map_scene = load(MAP)
	m.mission_seed = 5
	m.allowed_aircraft = [load(FIGHTER), load(BOMBER), load(SCOUT), load(SCOUT_T2)]
	m.swap_area_marker = &"area_airfield"
	m.swap_land_s = 3.0
	return m


func _run(seconds: float) -> void:
	for i: int in roundi(seconds / DT):
		_swap.tick(DT)


func _land() -> void:
	_world.position = Vector2(100.0, 100.0)
	_world.band = AltitudeBand.Band.LOW
	_run(3.2)


func test_validation_needs_two_aircraft_and_references_the_marker() -> void:
	var m: MissionDef = _mission()
	assert_array(m.referenced_markers()).contains([&"area_airfield"])
	m.allowed_aircraft = [load(FIGHTER)]
	assert_str(" | ".join(m.validate())).contains("needs at least two allowed aircraft")


func test_swap_needs_a_landing_on_the_airfield() -> void:
	_world.position = Vector2(100.0, 100.0)
	_world.band = AltitudeBand.Band.MID
	_run(5.0)
	assert_bool(_swap.available).is_false()
	assert_bool(_swap.swap(load(BOMBER) as AircraftDef)).is_false()
	_world.band = AltitudeBand.Band.LOW
	_run(2.0)
	assert_bool(_swap.available).is_false()
	_run(1.2)
	assert_bool(_swap.available).is_true()
	assert_array(_offers).contains_exactly([true])
	# Outside the area the offer ends.
	_world.position = Vector2(900.0, 900.0)
	_run(0.1)
	assert_bool(_swap.available).is_false()


func test_choices_are_the_other_allowed_aircraft() -> void:
	var ids: Array = _swap.choices().map(func(d: AircraftDef) -> StringName: return d.id)
	assert_array(ids).contains_exactly([&"blue_bomber_t1", &"blue_scout_t1", &"blue_scout_t2"])
	# Tier 1 is always unlocked; higher tiers only when the campaign unlocked them.
	var others: Array = [
		&"blue_biplane_t1",
		&"blue_falcon_t1",
		&"blue_goshawk_t1",
		&"blue_stork_t1",
		&"blue_condor_t1",
		&"blue_kestrel_t1"
	]
	_swap.unlocks = AircraftUnlocks.new()
	ids = _swap.choices().map(func(d: AircraftDef) -> StringName: return d.id)
	assert_array(ids).contains_exactly(([&"blue_bomber_t1", &"blue_scout_t1"] as Array) + others)
	_swap.unlocks.unlock(&"blue_scout_t2")
	ids = _swap.choices().map(func(d: AircraftDef) -> StringName: return d.id)
	assert_array(ids).contains_exactly(([&"blue_bomber_t1", &"blue_scout_t1", &"blue_scout_t2"] as Array) + others)


func test_swap_replaces_the_aircraft_in_place_with_full_hp_and_loadout() -> void:
	var target: CombatTarget = _player.combat_target
	_player.health.apply_damage(DamageInfo.new(30.0, DamageInfo.Type.BULLET, Team.Faction.RED, null))
	assert_float(_player.health.hp).is_less(_player.health.max_hp)
	assert_object(_player.bomb_bay).is_null()
	_land()
	var changed: Array[StringName] = []
	_player.definition_changed.connect(func(d: AircraftDef) -> void: changed.append(d.id))
	var bomber: AircraftDef = load(BOMBER)
	assert_bool(_swap.swap(bomber)).is_true()
	assert_str(String(_player.definition.id)).is_equal("blue_bomber_t1")
	assert_array(changed).contains_exactly([&"blue_bomber_t1"])
	assert_float(_player.health.hp).is_equal(float(bomber.max_hp))
	assert_object(_player.bomb_bay).is_not_null()
	assert_int(_player.bomb_bay.ammo_left).is_equal(bomber.secondary_ammo)
	# Same place and the same hit-test record (pools and HUD keep their references).
	assert_vector(Vector2(_player.flight.position.x, _player.flight.position.z)).is_equal_approx(
		Vector2(100.0, 100.0), Vector2(0.01, 0.01)
	)
	assert_object(_player.combat_target).is_same(target)
	assert_float(target.radius).is_equal(bomber.collision_radius)
	assert_int(_swap.swaps).is_equal(1)
	assert_bool(_swap.available).is_false()


func test_next_swap_needs_leaving_the_airfield_first() -> void:
	_land()
	assert_bool(_swap.swap(load(BOMBER) as AircraftDef)).is_true()
	_run(5.0)
	assert_bool(_swap.available).is_false()
	_world.position = Vector2(900.0, 900.0)
	_run(0.5)
	_land()
	assert_bool(_swap.available).is_true()
	assert_bool(_swap.swap(load(FIGHTER) as AircraftDef)).is_true()
	assert_str(String(_player.definition.id)).is_equal("blue_fighter_t1")
	assert_object(_player.bomb_bay).is_null()
