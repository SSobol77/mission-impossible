# SPDX-License-Identifier: GPL-2.0-only
extends GdUnitTestSuite

const SCENE: String = "res://src/flight/aircraft.tscn"
const DT: float = 1.0 / 60.0


func _spawn() -> Aircraft:
	var packed: PackedScene = load(SCENE)
	var aircraft: Aircraft = packed.instantiate()
	add_child(aircraft)
	auto_free(aircraft)
	# Drive ticks manually for determinism.
	aircraft.set_physics_process(false)
	return aircraft


func _turn_source(turn: float, ticks: int) -> ReplayInputSource:
	var intents: Array[ControlIntent] = []
	for i: int in ticks:
		var c: ControlIntent = ControlIntent.new()
		c.steer = Vector2(turn, 0.0)
		intents.append(c)
	return ReplayInputSource.new(intents)


func _run(aircraft: Aircraft, ticks: int) -> void:
	for i: int in ticks:
		aircraft._physics_process(DT)


func test_scene_instantiates_with_contract_nodes() -> void:
	var aircraft: Aircraft = _spawn()
	assert_object(aircraft.flight).is_not_null()
	assert_object(aircraft.find_child("Propeller", true, false)).is_not_null()
	assert_object(aircraft.get_node("Hitbox/CollisionShape3D")).is_not_null()
	var shape: SphereShape3D = (aircraft.get_node("Hitbox/CollisionShape3D") as CollisionShape3D).shape
	assert_float(shape.radius).is_equal(aircraft.definition.collision_radius)
	assert_float(aircraft.global_position.y).is_equal(120.0)
	var anim: AnimationPlayer = aircraft.find_children("*", "AnimationPlayer", true, false)[0]
	assert_bool(anim.is_playing()).is_true()
	assert_str(String(anim.current_animation)).is_equal("prop_spin")


func test_banks_right_wing_down_in_right_turn() -> void:
	var aircraft: Aircraft = _spawn()
	aircraft.input_source = _turn_source(1.0, 60)
	_run(aircraft, 60)
	var right_wing: Vector3 = aircraft.global_transform.basis.x
	assert_float(right_wing.y).is_less(-0.5)
	assert_float(aircraft.flight.heading).is_between(90.0, 130.0)


func test_banks_left_wing_down_in_left_turn_and_levels() -> void:
	var aircraft: Aircraft = _spawn()
	aircraft.input_source = _turn_source(-1.0, 60)
	_run(aircraft, 60)
	assert_float(aircraft.global_transform.basis.x.y).is_greater(0.5)
	_run(aircraft, 90)  # replay ended -> neutral input
	assert_float(absf(aircraft.global_transform.basis.x.y)).is_less(0.02)


func test_transform_faces_heading() -> void:
	var aircraft: Aircraft = _spawn()
	aircraft.place(Vector2(100.0, 50.0), 90.0)
	# Model forward is -Z; heading 90 means flying toward +X.
	var forward: Vector3 = -aircraft.global_transform.basis.z
	assert_vector(forward).is_equal_approx(Vector3(1.0, 0.0, 0.0), Vector3(1e-4, 1e-4, 1e-4))
	assert_vector(aircraft.global_position).is_equal_approx(Vector3(100.0, 120.0, 50.0), Vector3(1e-4, 1e-4, 1e-4))


func test_climb_pitches_nose_up() -> void:
	var aircraft: Aircraft = _spawn()
	var intents: Array[ControlIntent] = []
	var up: ControlIntent = ControlIntent.new()
	up.altitude_request = 1
	intents.append(up)
	aircraft.input_source = ReplayInputSource.new(intents)
	_run(aircraft, 30)
	var forward: Vector3 = -aircraft.global_transform.basis.z
	assert_float(forward.y).is_greater(0.05)


func test_aircraft_health_is_configured_from_definition() -> void:
	var aircraft: Aircraft = _spawn()
	assert_object(aircraft.health).is_not_null()
	assert_float(aircraft.health.max_hp).is_equal(float(aircraft.definition.max_hp))
	assert_float(aircraft.health.armor).is_equal(float(aircraft.definition.armor))
	assert_int(aircraft.health.team).is_equal(aircraft.definition.team)
	assert_float(aircraft.health.hp).is_equal(aircraft.health.max_hp)


func test_combat_target_follows_flight_state() -> void:
	var aircraft: Aircraft = _spawn()
	aircraft.place(Vector2(100, -50), 0.0)
	assert_vector(aircraft.combat_target.ground_pos).is_equal(Vector2(100, -50))
	assert_vector(aircraft.combat_target.previous_ground_pos).is_equal(Vector2(100, -50))
	assert_float(aircraft.combat_target.radius).is_equal(aircraft.definition.collision_radius)
	_run(aircraft, 10)
	var pos: Vector3 = aircraft.flight.position
	assert_vector(aircraft.combat_target.ground_pos).is_equal(Vector2(pos.x, pos.z))
	assert_int(aircraft.combat_target.band).is_equal(aircraft.flight.effective_band())
	assert_bool(aircraft.combat_target.is_alive()).is_true()


func test_primary_gun_fires_into_pool_on_trigger() -> void:
	var aircraft: Aircraft = _spawn()
	assert_object(aircraft.primary_gun).is_not_null()
	assert_str(String(aircraft.primary_gun.weapon.id)).is_equal(String(aircraft.definition.primary_weapon_id))
	var pool: ProjectilePool = auto_free(ProjectilePool.new())
	add_child(pool)
	pool.set_physics_process(false)
	aircraft.projectile_pool = pool
	var intents: Array[ControlIntent] = []
	for i: int in 30:
		var c: ControlIntent = ControlIntent.new()
		c.fire_primary = true
		intents.append(c)
	aircraft.input_source = ReplayInputSource.new(intents)
	_run(aircraft, 30)
	# 0.5 s at 14 rps -> 7 or 8 rounds in flight (none expired yet: lifetime ~1.08 s).
	assert_int(pool.active_count()).is_between(7, 8)
	assert_int(aircraft.primary_gun.rounds_fired_total).is_equal(pool.active_count())


func test_dead_aircraft_does_not_fire() -> void:
	var aircraft: Aircraft = _spawn()
	var pool: ProjectilePool = auto_free(ProjectilePool.new())
	add_child(pool)
	pool.set_physics_process(false)
	aircraft.projectile_pool = pool
	aircraft.health.apply_damage(DamageInfo.new(10000.0))
	var c: ControlIntent = ControlIntent.new()
	c.fire_primary = true
	var intents: Array[ControlIntent] = [c, c, c]
	aircraft.input_source = ReplayInputSource.new(intents)
	_run(aircraft, 3)
	assert_int(pool.active_count()).is_equal(0)
