# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## The one target of a pilot (M8-79).
extends GdUnitTestSuite

const DT: float = 1.0 / 60.0
const REACH: float = 900.0

var _selector: TargetSelector
var _muzzle: MuzzleState
var _targets: Array[CombatTarget] = []


func before_test() -> void:
	_selector = TargetSelector.new()
	_muzzle = MuzzleState.new()
	_muzzle.team = Team.Faction.BLUE
	_muzzle.height = 30.0
	_targets.clear()


func _add(at: Vector2, team: Team.Faction = Team.Faction.RED) -> CombatTarget:
	var health: Health = auto_free(Health.new())
	health.configure(100.0, 0.0, team)
	var target: CombatTarget = CombatTarget.new(health, 8.0, AltitudeBand.Band.LOW, at)
	target.reset(at, AltitudeBand.Band.LOW, 30.0)
	_targets.append(target)
	return target


func _wait(seconds: float) -> void:
	for i: int in roundi(seconds / DT):
		_selector.update(DT, false, _muzzle, REACH, _targets)


func _press() -> CombatTarget:
	_selector.update(DT, true, _muzzle, REACH, _targets)
	return _selector.target


func _look_at(target: CombatTarget) -> void:
	_muzzle.forward = (target.ground_pos - _muzzle.origin).normalized()


func test_takes_the_hostile_target_nearest_to_the_nose() -> void:
	_add(Vector2(0, -300), Team.Faction.BLUE)
	_add(Vector2(200, -400))
	var ahead: CombatTarget = _add(Vector2(20, -400))
	_add(Vector2(0, 300))
	_wait(0.1)
	assert_object(_selector.target).is_same(ahead)
	assert_bool(_selector.is_chosen).is_false()
	assert_array(_selector.as_list()).has_size(1)


func test_the_target_does_not_jump_while_the_nose_passes_over_others() -> void:
	var first: CombatTarget = _add(Vector2(0, -400))
	var other: CombatTarget = _add(Vector2(140, -400))
	_wait(0.2)
	_look_at(other)
	_wait(0.2)
	assert_object(_selector.target).is_same(first)
	_look_at(first)
	_wait(0.5)
	assert_object(_selector.target).is_same(first)
	_look_at(other)
	_wait(1.0)
	assert_object(_selector.target).is_same(other)


func test_next_goes_once_around_and_the_choice_holds() -> void:
	var a: CombatTarget = _add(Vector2(0, -400))
	var b: CombatTarget = _add(Vector2(60, -400))
	var c: CombatTarget = _add(Vector2(-130, -400))
	_wait(0.1)
	assert_object(_press()).is_same(b)
	assert_bool(_selector.is_chosen).is_true()
	assert_object(_press()).is_same(c)
	assert_object(_press()).is_same(a)
	assert_object(_press()).is_same(b)
	_look_at(c)
	_wait(2.0)
	assert_object(_selector.target).is_same(b)


func test_a_destroyed_or_distant_target_is_given_up() -> void:
	var a: CombatTarget = _add(Vector2(0, -400))
	var b: CombatTarget = _add(Vector2(30, -500))
	_wait(0.1)
	assert_object(_selector.target).is_same(a)
	a.health.apply_damage(DamageInfo.new(1e6))
	_wait(0.2)
	assert_object(_selector.target).is_same(b)
	b.reset(Vector2(0, -2000), AltitudeBand.Band.LOW, 30.0)
	_wait(TargetSelector.LOSE_AFTER_S * 0.5)
	assert_object(_selector.target).is_same(b)
	_wait(TargetSelector.LOSE_AFTER_S)
	assert_object(_selector.target).is_null()


func test_a_press_without_targets_does_nothing() -> void:
	assert_object(_press()).is_null()
	assert_bool(_selector.is_chosen).is_false()
