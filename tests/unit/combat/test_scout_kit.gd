# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Scout kit (M4-01): Mark ability (selection, cooldown, duration, damage multiplier) and the recon
## camera progress that resets when the photo is interrupted.
extends GdUnitTestSuite

const MAP: String = "res://content/missions/test_flight/map.tscn"
const BLUE: String = "res://content/aircraft/blue_scout_t1.tres"
const DT: float = 1.0 / 60.0

var _healths: Array[Health] = []


func after_test() -> void:
	for health: Health in _healths:
		health.free()
	_healths.clear()


func _def() -> MarkDef:
	var d: MarkDef = MarkDef.new()
	d.id = &"mark_test"
	d.range_m = 700.0
	d.cone_deg = 30.0
	d.cooldown_s = 12.0
	d.duration_s = 10.0
	d.damage_multiplier = 1.25
	return d


func _target(pos: Vector2, team: Team.Faction = Team.Faction.RED, armor: float = 0.0) -> CombatTarget:
	var health: Health = Health.new()
	health.configure(500.0, armor, team)
	_healths.append(health)
	return CombatTarget.new(health, 6.0, AltitudeBand.Band.MID, pos)


## Blue shooter at the origin facing -Z (north).
func _muzzle() -> MuzzleState:
	var m: MuzzleState = MuzzleState.new()
	m.origin = Vector2.ZERO
	m.forward = Vector2(0, -1)
	m.team = Team.Faction.BLUE
	return m


func _bullet(amount: float, team: Team.Faction) -> DamageInfo:
	return DamageInfo.new(amount, DamageInfo.Type.BULLET, team, null)


func test_mark_multiplies_damage_from_the_marking_team_only() -> void:
	var mark: MarkAbility = MarkAbility.new(_def())
	var enemy: CombatTarget = _target(Vector2(0, -300))
	mark.update(DT, true, _muzzle(), [enemy])
	assert_object(mark.target).is_same(enemy)
	assert_bool(enemy.health.is_marked()).is_true()
	# +25 % from Blue (the marking team), unchanged from the environment.
	assert_float(enemy.health.apply_damage(_bullet(20.0, Team.Faction.BLUE))).is_equal_approx(25.0, 1e-4)
	assert_float(enemy.health.apply_damage(_bullet(20.0, Team.Faction.NEUTRAL))).is_equal_approx(20.0, 1e-4)


func test_mark_multiplier_applies_before_armour() -> void:
	var mark: MarkAbility = MarkAbility.new(_def())
	var enemy: CombatTarget = _target(Vector2(0, -300), Team.Faction.RED, 4.0)
	mark.update(DT, true, _muzzle(), [enemy])
	# (20 × 1.25) − 4 = 21, not 20 × 1.25 − ... after armour (20.0).
	assert_float(enemy.health.apply_damage(_bullet(20.0, Team.Faction.BLUE))).is_equal_approx(21.0, 1e-4)


func test_mark_picks_the_target_closest_to_the_nose() -> void:
	var mark: MarkAbility = MarkAbility.new(_def())
	var off_axis: CombatTarget = _target(Vector2(60, -300))
	var on_axis: CombatTarget = _target(Vector2(0, -500))
	var behind: CombatTarget = _target(Vector2(0, 200))
	var friend: CombatTarget = _target(Vector2(0, -100), Team.Faction.BLUE)
	var far: CombatTarget = _target(Vector2(0, -800))
	assert_object(mark.pick(_muzzle(), [off_axis, on_axis, behind, friend, far])).is_same(on_axis)


func test_press_without_candidate_spends_no_cooldown() -> void:
	var mark: MarkAbility = MarkAbility.new(_def())
	var rejected: Array[bool] = []
	mark.mark_rejected.connect(func(on_cooldown: bool) -> void: rejected.append(on_cooldown))
	mark.update(DT, true, _muzzle(), [_target(Vector2(0, 300))])
	assert_object(mark.target).is_null()
	assert_bool(mark.is_ready()).is_true()
	assert_array(rejected).contains_exactly([false])


func test_cooldown_blocks_a_second_mark_until_it_runs_out() -> void:
	var mark: MarkAbility = MarkAbility.new(_def())
	var first: CombatTarget = _target(Vector2(0, -300))
	var second: CombatTarget = _target(Vector2(0, -400))
	mark.update(DT, true, _muzzle(), [first])
	assert_float(mark.cooldown_ratio()).is_equal_approx(0.0, 1e-4)
	mark.update(1.0, true, _muzzle(), [second])
	assert_object(mark.target).is_same(first)
	# 12 s cooldown from the press.
	for i: int in 11:
		mark.update(1.0, false, _muzzle(), [first, second])
	assert_bool(mark.is_ready()).is_true()
	first.health.apply_damage(_bullet(1000.0, Team.Faction.BLUE))
	mark.update(DT, true, _muzzle(), [first, second])
	assert_object(mark.target).is_same(second)
	assert_int(mark.marks_total).is_equal(2)


func test_mark_expires_after_its_duration() -> void:
	var mark: MarkAbility = MarkAbility.new(_def())
	var enemy: CombatTarget = _target(Vector2(0, -300))
	var ended: Array[CombatTarget] = []
	mark.mark_ended.connect(func(t: CombatTarget) -> void: ended.append(t))
	mark.update(DT, true, _muzzle(), [enemy])
	mark.update(9.9, false, _muzzle(), [enemy])
	assert_bool(enemy.health.is_marked()).is_true()
	mark.update(0.2, false, _muzzle(), [enemy])
	assert_bool(enemy.health.is_marked()).is_false()
	assert_object(mark.target).is_null()
	assert_int(ended.size()).is_equal(1)
	assert_float(enemy.health.apply_damage(_bullet(20.0, Team.Faction.BLUE))).is_equal_approx(20.0, 1e-4)


func test_mark_ends_when_the_target_dies_or_on_cancel() -> void:
	var mark: MarkAbility = MarkAbility.new(_def())
	var enemy: CombatTarget = _target(Vector2(0, -300))
	mark.update(DT, true, _muzzle(), [enemy])
	enemy.health.apply_damage(_bullet(1000.0, Team.Faction.BLUE))
	mark.update(DT, false, _muzzle(), [enemy])
	assert_object(mark.target).is_null()
	mark.cancel(true)
	assert_bool(mark.is_ready()).is_true()
	var other: CombatTarget = _target(Vector2(0, -300))
	mark.update(DT, true, _muzzle(), [other])
	mark.cancel()
	assert_bool(other.health.is_marked()).is_false()
	assert_bool(mark.is_ready()).is_false()


func test_revive_clears_a_mark() -> void:
	var health: Health = Health.new()
	_healths.append(health)
	health.configure(100.0, 0.0, Team.Faction.RED)
	health.set_mark(1.25, Team.Faction.BLUE)
	health.apply_damage(_bullet(200.0, Team.Faction.BLUE))
	health.revive()
	assert_bool(health.is_marked()).is_false()


func test_mark_def_validation() -> void:
	assert_bool(_def().validate().is_empty()).is_true()
	var bad: MarkDef = _def()
	bad.damage_multiplier = 0.9
	bad.cooldown_s = 0.0
	assert_int(bad.validate().size()).is_equal(2)
	var scout: AircraftDef = load(BLUE)
	assert_object(scout.mark).is_not_null()
	assert_float(scout.mark.damage_multiplier).is_equal(1.25)
	assert_float(scout.mark.cooldown_s).is_equal(12.0)


# --- Recon camera progress ---


func _recon_director(world: FakeMissionWorld) -> MissionDirector:
	var recon: ReconTargetsDef = ReconTargetsDef.new()
	recon.id = &"photo"
	recon.role = ObjectiveDef.Role.PRIMARY
	recon.title_key = &"K"
	recon.target_markers = [&"t1"]
	recon.photo_range_m = 250.0
	recon.photo_time_s = 1.5
	var m: MissionDef = MissionDef.new()
	m.id = &"unit"
	m.title_key = &"T"
	m.briefing_key = &"B"
	m.map_scene = load(MAP)
	m.mission_seed = 1
	m.allowed_aircraft = [load(BLUE)]
	var bonus: SurviveForDef = SurviveForDef.new()
	bonus.id = &"bonus"
	bonus.role = ObjectiveDef.Role.BONUS
	bonus.title_key = &"K"
	bonus.duration_s = 3000.0
	m.objectives = [recon, bonus]
	m.rewards = RewardDef.new()
	world.markers[&"t1"] = Vector2.ZERO
	var director: MissionDirector = auto_free(MissionDirector.new())
	add_child(director)
	director.set_physics_process(false)
	director.start(m, world)
	return director


func _run(director: MissionDirector, seconds: float) -> void:
	for i: int in roundi(seconds / DT):
		director.tick(DT)


func test_camera_progress_resets_when_leaving_range() -> void:
	var world: FakeMissionWorld = FakeMissionWorld.new()
	var director: MissionDirector = _recon_director(world)
	_run(director, 1.0)
	assert_float(HudCameraRing.progress_of(director.objectives())).is_equal_approx(1.0 / 1.5, 0.02)
	world.position = Vector2(251, 0)
	director.tick(DT)
	assert_float(HudCameraRing.progress_of(director.objectives())).is_equal(0.0)
	world.position = Vector2(249, 0)
	_run(director, 1.0)
	assert_int(HudCameraRing.photos_of(director.objectives())).is_equal(0)
	_run(director, 0.55)
	assert_int(HudCameraRing.photos_of(director.objectives())).is_equal(1)
	assert_int(director.objective_state(&"photo")).is_equal(ObjectiveDef.State.COMPLETED)


func test_camera_progress_resets_when_the_camera_is_released() -> void:
	var world: FakeMissionWorld = FakeMissionWorld.new()
	var director: MissionDirector = _recon_director(world)
	_run(director, 1.2)
	world.camera = false
	director.tick(DT)
	assert_float(HudCameraRing.progress_of(director.objectives())).is_equal(0.0)
	world.camera = true
	_run(director, 1.4)
	assert_int(HudCameraRing.photos_of(director.objectives())).is_equal(0)


func test_camera_ring_signals_interruption_and_completed_photo() -> void:
	var ring: HudCameraRing = auto_free(HudCameraRing.new())
	add_child(ring)
	var events: Array[String] = []
	ring.interrupted.connect(func() -> void: events.append("interrupted"))
	ring.photo_taken.connect(func() -> void: events.append("photo"))
	ring.set_state(0.0, false, 0)
	assert_bool(ring.visible).is_false()
	ring.set_state(0.0, true, 0)
	assert_bool(ring.visible).is_true()
	ring.set_state(0.5, true, 0)
	ring.set_state(0.0, true, 0)
	assert_bool(ring.flash_interrupted).is_true()
	ring.set_state(0.9, true, 0)
	ring.set_state(0.0, true, 1)
	assert_array(events).contains_exactly(["interrupted", "photo"])
	assert_bool(ring.flash_interrupted).is_false()
	ring.set_state(0.0, false, 1)
	ring.advance(HudCameraRing.FLASH_S + 0.01)
	assert_bool(ring.visible).is_false()
