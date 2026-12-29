# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Gunsight on the Dogfight HUD, and the height shown by the band gauge (M8-10).
extends GdUnitTestSuite

const SANDBOX: String = "res://src/mission/dogfight_sandbox.tscn"

var _sandbox: FlightSandbox
var _sight: HudGunsight
var _enemy: Aircraft


func after_test() -> void:
	SceneRouter.current_params = {}
	Settings.set_value(&"controls", &"flight_view", FlightView.BEHIND)


func before_test() -> void:
	Rng.seed_mission(42)
	Settings.set_value(&"controls", &"flight_view", FlightView.ABOVE)
	SceneRouter.current_params = {}
	_sandbox = (load(SANDBOX) as PackedScene).instantiate()
	_sandbox.use_device_input = false
	add_child(_sandbox)
	auto_free(_sandbox)
	_sight = _sandbox.get_node(^"CombatHud/Gunsight")
	var director: DogfightDirector = _sandbox.get_node(^"DogfightDirector")
	_enemy = director.enemies[0]
	for other: Aircraft in director.enemies:
		other.set_physics_process(false)
		other.place(Vector2(3000.0, 3000.0), 0.0)
	_sandbox.aircraft.set_physics_process(false)
	_sandbox.aircraft.place(Vector2.ZERO, 0.0, AltitudeBand.Band.MID)
	_sandbox.aircraft.primary_gun.aim_assist_enabled = true
	for target: CombatTarget in _sandbox.projectile_pool.targets().duplicate():
		if target.is_ground:
			_sandbox.projectile_pool.unregister_target(target)


func _look() -> void:
	var aircraft: Aircraft = _sandbox.aircraft
	if not aircraft.is_destroyed():
		aircraft.targeting.update(0.1, false, aircraft.muzzle_now(), 1200.0, _sandbox.projectile_pool.targets())
	_sight.advance(HudGunsight.PICK_INTERVAL_S)


func test_reticle_without_target() -> void:
	_look()
	assert_bool(_sight.is_active).is_true()
	assert_int(_sight.sight.status).is_equal(GunSight.Status.NO_TARGET)
	assert_str(_sight.label_text()).is_equal("")


func test_lined_up_target_is_ready_with_distance() -> void:
	_enemy.place(Vector2(0.0, -300.0), 0.0)
	_look()
	assert_int(_sight.sight.status).is_equal(GunSight.Status.READY)
	# The label beside the sight has the distance; without it the sight shows it.
	assert_str(_sight.label_text()).is_equal("")
	_sight.has_label = false
	assert_str(_sight.label_text()).is_equal("300m")
	assert_float(_sight.pipper_point.distance_to(_sight.reticle_point)).is_less(HudGunsight.RING_RADIUS)


## M8-79: from behind the ring stands over the place the rounds reach, so the pipper lies on a target that stands still.
func test_from_behind_the_sight_stands_at_the_distance_of_the_target() -> void:
	Settings.set_value(&"controls", &"flight_view", FlightView.BEHIND)
	_sandbox.camera_rig.snap()
	_enemy.flight.speed = 0.0
	_enemy.place(Vector2(4.0, -350.0), 0.0)
	_enemy.flight.speed = 0.0
	_enemy.combat_target.velocity = Vector2.ZERO
	for i: int in 20:
		_look()
	assert_bool(_sight.at_target).is_true()
	assert_float(_sight.sight_distance).is_equal_approx(350.0, 5.0)
	var on_screen: Vector2 = _sight.camera.unproject_position(_enemy.global_position)
	assert_float(_sight.pipper_point.distance_to(on_screen)).is_less(12.0)


func test_target_far_above_asks_to_climb() -> void:
	_enemy.place(Vector2(0.0, -250.0), 0.0, AltitudeBand.Band.HIGH)
	_look()
	assert_int(_sight.sight.status).is_equal(GunSight.Status.CLIMB)
	assert_str(_sight.label_text()).is_equal("180m")


func test_in_a_dive_the_reticle_sinks_and_a_cross_marks_the_ground() -> void:
	_look()
	var level: Vector2 = _sight.reticle_point
	assert_bool(_sight.impact_point.is_finite()).is_false()
	var dive: ControlIntent = ControlIntent.new()
	dive.pitch = -1.0
	for i: int in 60:
		_sandbox.aircraft.flight.step(dive, 1.0 / 60.0)
	_sandbox.aircraft._apply_state()
	_sandbox.aircraft.reset_physics_interpolation()
	_look()
	assert_float(_sight.reticle_point.y).is_greater(level.y)
	assert_bool(_sight.impact_point.is_finite()).is_true()


func test_sight_is_hidden_without_aircraft_and_in_the_steep_part_of_a_loop() -> void:
	_sandbox.aircraft.flight.pitch = 85.0
	_look()
	assert_bool(_sight.is_active).is_false()
	_sandbox.aircraft.flight.pitch = 0.0
	_sandbox.aircraft.health.apply_damage(DamageInfo.new(1e6))
	_look()
	assert_bool(_sight.is_active).is_false()


func test_band_gauge_follows_the_height() -> void:
	var bands: AltitudeBandsDef = _sandbox.aircraft.flight.bands
	assert_float(HudBandGauge.level_of(bands.low_height, bands)).is_equal(0.0)
	assert_float(HudBandGauge.level_of(bands.mid_height, bands)).is_equal(1.0)
	assert_float(HudBandGauge.level_of((bands.mid_height + bands.high_height) * 0.5, bands)).is_equal_approx(1.5, 1e-6)
	assert_float(HudBandGauge.level_of(bands.high_height + 60.0, bands)).is_equal(2.0)
