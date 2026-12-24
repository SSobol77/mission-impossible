# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## M7-02 acceptance: wind moves aircraft and bombs, and the bomb sight preview predicts the wind-
## shifted impact exactly as the bomb then falls (same fixed-tick setup as test_bomber_kit.gd).
extends GdUnitTestSuite

const SCENE: String = "res://src/flight/aircraft.tscn"
const BOMBER: String = "res://content/aircraft/blue_bomber_t1.tres"
const DT: float = 1.0 / 60.0
const PRESS_TICK: int = 30
## Crosswind from the west plus a headwind component, m/s.
const WIND: Vector2 = Vector2(12.0, 5.0)

var _pool: ProjectilePool
var _bombs: BombPool
## Release height of the last `_drop` (the aircraft scene's band heights).
var _height: float = 0.0


func before_test() -> void:
	_pool = auto_free(ProjectilePool.new())
	add_child(_pool)
	_pool.set_physics_process(false)
	_bombs = auto_free(BombPool.new())
	add_child(_bombs)
	_bombs.set_physics_process(false)
	_bombs.projectile_pool = _pool


func after_test() -> void:
	WeatherState.active = null


class PressSecondary:
	extends InputSource
	var turn: float

	func _init(p_turn: float) -> void:
		turn = p_turn

	func poll(tick: int) -> ControlIntent:
		var intent: ControlIntent = ControlIntent.neutral()
		intent.steer = Vector2(turn, 0.0)
		intent.fire_secondary = tick == PRESS_TICK
		return intent


func _windy(wind: Vector2) -> void:
	var def: WeatherDef = WeatherDef.new()
	def.wind_m_s = wind
	WeatherState.active = WeatherState.new(def)


## Flies a bomber, releases one bomb at PRESS_TICK; returns [preview on the release tick, impact].
func _drop(band: AltitudeBand.Band, turn: float) -> Array[Vector2]:
	var aircraft: Aircraft = (load(SCENE) as PackedScene).instantiate()
	aircraft.definition = load(BOMBER)
	add_child(aircraft)
	auto_free(aircraft)
	aircraft.set_physics_process(false)
	aircraft.projectile_pool = _pool
	aircraft.bomb_pool = _bombs
	_pool.band_heights = aircraft.band_heights
	aircraft.place(Vector2(0, 2000), 30.0, band)
	_height = aircraft.band_heights.height_of(band)
	aircraft.input_source = PressSecondary.new(turn)
	var impacts: Array[Vector2] = []
	var on_impact: Callable = func(at: Vector2, _w: WeaponDef, _h: int) -> void: impacts.append(at)
	_bombs.bomb_impact.connect(on_impact)
	var preview: Vector2 = Vector2.INF
	for i: int in 900:
		if aircraft.tick == PRESS_TICK:
			preview = aircraft.bomb_impact_preview()
		aircraft._physics_process(DT)
		_bombs.step(DT)
		_pool.step(DT)
		if not impacts.is_empty():
			break
	_bombs.bomb_impact.disconnect(on_impact)
	assert_int(impacts.size()).is_equal(1)
	return [preview, impacts[0]]


func test_bomb_sight_preview_matches_the_impact_in_wind() -> void:
	_windy(WIND)
	for band: AltitudeBand.Band in [AltitudeBand.Band.LOW, AltitudeBand.Band.MID]:
		for turn: float in [0.0, 0.6]:
			var result: Array[Vector2] = _drop(band, turn)
			var error: float = result[1].distance_to(result[0])
			# The preview is read one tick before release (what the pilot saw); same bound as calm air.
			(
				assert_float(error)
				. override_failure_message("band %d turn %s: preview off by %.2f m in wind" % [band, turn, error])
				. is_less_equal(3.0)
			)


func test_wind_shifts_the_impact_by_the_predicted_drift() -> void:
	WeatherState.active = null
	var calm: Array[Vector2] = _drop(AltitudeBand.Band.MID, 0.0)
	_windy(WIND)
	var windy: Array[Vector2] = _drop(AltitudeBand.Band.MID, 0.0)
	var shift: Vector2 = windy[1] - calm[1]
	# Release point drifts with the carrier for PRESS_TICK ticks, then the bomb carries the carrier's
	# wind plus wind_drift × wind for its fall time.
	var bomb: WeaponDef = load("res://content/weapons/bomb_250.tres")
	var fall: float = BombPool.fall_time(_height, bomb.fall_gravity)
	var expected: Vector2 = WIND * (PRESS_TICK * DT) + WIND * (1.0 + bomb.wind_drift) * fall
	assert_float(shift.distance_to(expected)).is_less_equal(1.0)
	assert_float(shift.length()).is_greater(50.0)
	# The sight moved with it: the windy preview is the windy impact, not the calm one.
	assert_float(windy[0].distance_to(windy[1])).is_less(windy[0].distance_to(calm[1]))
