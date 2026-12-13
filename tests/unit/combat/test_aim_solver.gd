# SPDX-License-Identifier: GPL-2.0-only
extends GdUnitTestSuite

const SPEED: float = 600.0


func _target(pos: Vector2, vel: Vector2, team: Team.Faction = Team.Faction.RED) -> CombatTarget:
	var health: Health = auto_free(Health.new())
	health.configure(100.0, 0.0, team)
	var t: CombatTarget = CombatTarget.new(health, 6.0, AltitudeBand.Band.MID, pos)
	t.velocity = vel
	return t


func _weapon() -> WeaponDef:
	var w: WeaponDef = load("res://content/weapons/twin_mg.tres")
	return w.duplicate()


func test_intercept_time_matches_analytic_solution_for_crossing_target() -> void:
	# Target 400 m ahead crossing at 100 m/s: (100 t)^2 + 400^2 = (600 t)^2 -> t = 400 / sqrt(350000).
	var t: float = AimSolver.intercept_time(Vector2(0, -400), Vector2(100, 0), SPEED)
	assert_float(t).is_equal_approx(400.0 / sqrt(350000.0), 1e-6)


func test_intercept_time_head_on_and_receding() -> void:
	# Closing: 400 / (600 + 100); receding: 400 / (600 - 100).
	assert_float(AimSolver.intercept_time(Vector2(0, -400), Vector2(0, 100), SPEED)).is_equal_approx(
		400.0 / 700.0, 1e-6
	)
	assert_float(AimSolver.intercept_time(Vector2(0, -400), Vector2(0, -100), SPEED)).is_equal_approx(
		400.0 / 500.0, 1e-6
	)


func test_no_solution_when_target_outruns_projectile() -> void:
	assert_float(AimSolver.intercept_time(Vector2(0, -400), Vector2(0, -700), SPEED)).is_equal(INF)
	assert_object(AimSolver.intercept_direction(Vector2(0, -400), Vector2(0, -700), SPEED)).is_equal(Vector2.ZERO)


func test_equal_speed_linear_case() -> void:
	# Target approaches at exactly muzzle speed: |r| = 400, closing 600 + 600 along the line.
	assert_float(AimSolver.intercept_time(Vector2(0, -400), Vector2(0, 600), SPEED)).is_equal_approx(
		400.0 / 1200.0, 1e-6
	)


func test_projectile_along_intercept_direction_meets_target() -> void:
	# Randomised check of the invariant |r + w t| == s t along the returned direction.
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 11
	for i: int in 500:
		var r: Vector2 = Vector2(rng.randf_range(-800, 800), rng.randf_range(-800, 800))
		var w: Vector2 = Vector2(rng.randf_range(-200, 200), rng.randf_range(-200, 200))
		var t: float = AimSolver.intercept_time(r, w, SPEED)
		assert_float(t).is_less(INF)
		var dir: Vector2 = AimSolver.intercept_direction(r, w, SPEED)
		var projectile_at_t: Vector2 = dir * SPEED * t
		var target_at_t: Vector2 = r + w * t
		assert_float(projectile_at_t.distance_to(target_at_t)).is_less(1e-2)


func test_lead_point_includes_shooter_velocity() -> void:
	# Shooter and target fly in formation: relative velocity zero, lead point = target pos + v t.
	var lead: Vector2 = AimSolver.lead_point(Vector2.ZERO, Vector2(0, -80), Vector2(0, -300), Vector2(0, -80), SPEED)
	assert_float(lead.y).is_equal_approx(-300.0 - 80.0 * 0.5, 1e-4)


func test_pick_target_prefers_smallest_angle_and_respects_rules() -> void:
	var weapon: WeaponDef = _weapon()
	var near_axis: CombatTarget = _target(Vector2(5, -300), Vector2.ZERO)
	var off_axis: CombatTarget = _target(Vector2(25, -300), Vector2.ZERO)
	var friendly: CombatTarget = _target(Vector2(0, -200), Vector2.ZERO, Team.Faction.BLUE)
	var out_of_range: CombatTarget = _target(Vector2(0, -900), Vector2.ZERO)
	var other_band: CombatTarget = _target(Vector2(0, -250), Vector2.ZERO)
	other_band.band = AltitudeBand.Band.HIGH
	var targets: Array[CombatTarget] = [off_axis, friendly, out_of_range, other_band, near_axis]
	var picked: CombatTarget = AimSolver.pick_target(
		Vector2.ZERO,
		Vector2.ZERO,
		Vector2(0, -1),
		AltitudeBand.Band.MID,
		Team.Faction.BLUE,
		0,
		weapon,
		6.0,
		650.0,
		targets
	)
	assert_object(picked).is_same(near_axis)
	var none: CombatTarget = AimSolver.pick_target(
		Vector2.ZERO,
		Vector2.ZERO,
		Vector2(1, 0),
		AltitudeBand.Band.MID,
		Team.Faction.BLUE,
		0,
		weapon,
		6.0,
		650.0,
		targets
	)
	assert_object(none).is_null()
