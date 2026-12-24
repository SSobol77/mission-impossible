# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## HoldPointDef (M4-09): uninterrupted ownership of a ground battle capture point for `hold_s`,
## progress in whole seconds, reset on losing the point, validation. Driven by FakeMissionWorld.
extends GdUnitTestSuite

const DT: float = 0.25

var _world: FakeMissionWorld


func before_test() -> void:
	_world = FakeMissionWorld.new()


func _def(hold_s: float = 10.0) -> HoldPointDef:
	var d: HoldPointDef = HoldPointDef.new()
	d.id = &"hold"
	d.title_key = &"T"
	d.capture_marker = &"cp_ford"
	d.hold_s = hold_s
	return d


func _runtime(d: HoldPointDef) -> ObjectiveRuntime:
	var r: ObjectiveRuntime = ObjectiveRuntime.new(d)
	r.transition(ObjectiveDef.State.ACTIVE, 0.0)
	return r


func _run(r: ObjectiveRuntime, seconds: float) -> ObjectiveDef.State:
	var state: ObjectiveDef.State = ObjectiveDef.State.ACTIVE
	for i: int in roundi(seconds / DT):
		state = r.evaluate(_world, null, i * DT, DT)
		if state != ObjectiveDef.State.ACTIVE:
			break
	return state


func test_completes_after_uninterrupted_hold() -> void:
	var r: ObjectiveRuntime = _runtime(_def(10.0))
	assert_int(_run(r, 5.0)).is_equal(ObjectiveDef.State.ACTIVE)
	assert_int(r.progress).is_equal(0)
	_world.capture_owners[&"cp_ford"] = Team.Faction.BLUE
	assert_int(_run(r, 6.0)).is_equal(ObjectiveDef.State.ACTIVE)
	assert_int(r.goal).is_equal(10)
	assert_int(r.progress).is_equal(6)
	assert_int(_run(r, 4.0)).is_equal(ObjectiveDef.State.COMPLETED)


func test_losing_the_point_restarts_the_count() -> void:
	var r: ObjectiveRuntime = _runtime(_def(10.0))
	_world.capture_owners[&"cp_ford"] = Team.Faction.BLUE
	_run(r, 8.0)
	_world.capture_owners[&"cp_ford"] = Team.Faction.NEUTRAL
	_run(r, 0.25)
	assert_float(r.held_s).is_equal(0.0)
	assert_int(r.progress).is_equal(0)
	_world.capture_owners[&"cp_ford"] = Team.Faction.BLUE
	assert_int(_run(r, 9.0)).is_equal(ObjectiveDef.State.ACTIVE)


func test_red_hold_counts_for_red_only() -> void:
	var d: HoldPointDef = _def(2.0)
	d.team = Team.Faction.RED
	var r: ObjectiveRuntime = _runtime(d)
	_world.capture_owners[&"cp_ford"] = Team.Faction.BLUE
	assert_int(_run(r, 5.0)).is_equal(ObjectiveDef.State.ACTIVE)
	_world.capture_owners[&"cp_ford"] = Team.Faction.RED
	assert_int(_run(r, 2.5)).is_equal(ObjectiveDef.State.COMPLETED)


func test_hold_fails_with_the_objective_time_limit() -> void:
	var d: HoldPointDef = _def(10.0)
	d.time_limit_s = 3.0
	var r: ObjectiveRuntime = _runtime(d)
	assert_int(_run(r, 4.0)).is_equal(ObjectiveDef.State.FAILED)


func test_validation() -> void:
	assert_array(_def().validate()).is_empty()
	assert_array(_def().referenced_markers()).contains_exactly([&"cp_ford"])
	var bad: HoldPointDef = _def()
	bad.capture_marker = &""
	bad.team = Team.Faction.NEUTRAL
	var errors: PackedStringArray = bad.validate()
	assert_int(errors.size()).is_equal(2)
	assert_str(errors[0]).contains("capture_marker")
	assert_str(errors[1]).contains("Blue or Red")
	assert_array(bad.referenced_markers()).is_empty()


func test_mission_with_hold_point_needs_a_ground_battle() -> void:
	var m: MissionDef = load("res://content/missions/m03/mission.tres").duplicate() as MissionDef
	assert_array(m.validate()).is_empty()
	m.ground_battle = null
	assert_str(", ".join(m.validate())).contains("HoldPoint 'hold_ford' needs ground_battle")


func test_worlds_without_a_ground_battle_report_neutral() -> void:
	var r: ObjectiveRuntime = _runtime(_def(1.0))
	assert_int(_world.capture_owner(&"cp_ford")).is_equal(Team.Faction.NEUTRAL)
	assert_int(_run(r, 3.0)).is_equal(ObjectiveDef.State.ACTIVE)
