# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## The qualification cases of the owner's specification for one definition (M8-84, docs/17-flight-physics.md §9):
## F01..F16 and S01..S10 for the crewed aircraft at real scale, D01..D04 for the drones on the simple flight.
## Every case measures and compares with the acceptance windows of `fdm_balance_profiles_v1.json`; nothing is corrected
## here to make it pass. Used by `tools/flight_qualify.gd`.
class_name FlightCases
extends RefCounted


## One comparison of a case.
class Check:
	extends RefCounted
	var name: String
	var value: float
	var lowest: float
	var highest: float

	func _init(p_name: String, p_value: float, p_lowest: float, p_highest: float) -> void:
		name = p_name
		value = p_value
		lowest = p_lowest
		highest = p_highest

	func is_met() -> bool:
		return is_finite(value) and value >= lowest and value <= highest

	func as_dictionary() -> Dictionary:
		return {
			"name": name,
			"value": snappedf(value, 0.00001) if is_finite(value) else null,
			"lowest": lowest if is_finite(lowest) else null,
			"highest": highest if is_finite(highest) else null,
			"met": is_met()
		}


const AIRCRAFT_FOLDER: String = "res://content/aircraft/"
const DRONE_FOLDER: String = "res://content/units/drones/"
const BANDS_FILE: String = "res://content/flight/altitude_bands.tres"

## Figures of other aircraft, measured once per run: id -> Dictionary.
static var _figures: Dictionary[String, Dictionary] = {}
static var _entries: Dictionary[String, Dictionary] = {}

var def: AircraftDef
## Entry of the specification: `seed`, `acceptance_windows` or, for a drone, `baseline`.
var entry: Dictionary
var rig: FlightRig
var checks: Array[Check] = []
var telemetry: Array[PackedStringArray] = []
var substeps: int = SegmentDynamics.SUBSTEPS
## Length of F02 with the averaging window. The specification says 90 s; owner decision 2026-12-29: 180 s.
var full_speed_seconds: float = 180.0
## True: every flight of the case is recorded.
var records: bool = false


static func definition(id: String) -> AircraftDef:
	for folder: String in [AIRCRAFT_FOLDER, DRONE_FOLDER]:
		if ResourceLoader.exists(folder + id + ".tres"):
			return load(folder + id + ".tres") as AircraftDef
	return null


func _init(p_def: AircraftDef, p_entry: Dictionary) -> void:
	def = p_def
	entry = p_entry


## Runs `case_name` ("F07_BANK_TURN"); false when there is no such case.
func run(case_name: String) -> bool:
	checks.clear()
	telemetry.clear()
	var cases: Dictionary[String, Callable] = {
		"F01": _trim,
		"F02": _full_speed,
		"F03": _stall,
		"F04": _roll,
		"F05": _pitch,
		"F06": _yaw,
		"F07": _bank_turn,
		"F08": _energy,
		"F09": _wind,
		"F10": _assist,
		"F11": _state_round_trip,
		"F12": _ground,
		"F13": _bands,
		"F14": _replay,
		"F15": _load_and_reset,
		"F16": _spawn_and_swap,
		"S01": _low_speed,
		"S02": _cruise_tiers,
		"S03": _gentle_roll,
		"S04": _axis_feel,
		"S05": _engine_lag,
		"S06": _stall_and_drag,
		"S07": _load_and_inertia,
		"S08": _slow_response,
		"S09": _light_bomber,
		"S10": _wide_turn,
		"D01": _drone_resource,
		"D02": _drone_motion,
		"D03": _drone_bands,
		"D04": _drone_replay,
	}
	var key: String = case_name.left(3)
	if not cases.has(key):
		return false
	if not def.is_drone:
		rig = _new_rig(def)
	cases[key].call()
	return true


func _new_rig(p_def: AircraftDef) -> FlightRig:
	var out: FlightRig = FlightRig.new(p_def)
	out.substeps = substeps
	out.physics.substeps = substeps
	if records:
		out.records = true
		out.telemetry = telemetry
	return out


func _expect(name: String, value: float, lowest: float, highest: float) -> void:
	checks.append(Check.new(name, value, lowest, highest))


func _expect_true(name: String, is_met: bool) -> void:
	checks.append(Check.new(name, float(is_met), 1.0, 1.0))


func _expect_window(name: String, value: float, window: String) -> void:
	var windows: Dictionary = entry["acceptance_windows"]
	var limits: Array = windows[window]
	_expect(name, value, _number(limits[0]), _number(limits[1]))


func _seed(key: String) -> float:
	var data: Dictionary = entry["seed"]
	return _number(data[key])


static func _number(value: Variant) -> float:
	return float(str(value))


func _is_heavy() -> bool:
	return def.role == AircraftDef.Role.BOMBER


## Runs `pilot` and returns the averages of `reads` over the last `window` seconds.
func _average(p_rig: FlightRig, pilot: Callable, seconds: float, window: float, reads: Callable) -> PackedFloat64Array:
	p_rig.fly(null, seconds - window, Callable(), pilot)
	var sums: PackedFloat64Array = PackedFloat64Array()
	var ticks: Array[int] = [0]
	var add: Callable = func() -> void:
		var now: PackedFloat64Array = reads.call()
		if sums.is_empty():
			sums.resize(now.size())
		for i: int in now.size():
			sums[i] += now[i]
		ticks[0] += 1
	p_rig.fly(null, window, add, pilot)
	for i: int in sums.size():
		sums[i] /= ticks[0]
	return sums


# ---- F: every aircraft ---------------------------------------------------------------------------------------------


func _trim() -> void:
	var neutral: ControlIntent = FlightRig.manual(0.0, 0.0)
	rig.fly(neutral, 20.0)
	var sum: Array[float] = [0.0, 0.0]
	var most: PackedFloat64Array = PackedFloat64Array([0.0, 0.0])
	var before: PackedFloat32Array = rig.physics.pack()
	rig.fly(
		neutral,
		10.0,
		func() -> void:
			sum[0] += rig.flight.speed
			most[0] = maxf(most[0], absf(rig.flight.vertical_speed))
			var turning: Vector3 = rig.rates().abs()
			most[1] = maxf(most[1], maxf(turning.x, maxf(turning.y, turning.z)))
	)
	var after: PackedFloat32Array = rig.physics.pack()
	_expect_window("speed_mps", sum[0] / 600.0, "cruise_mps")
	_expect("climb_most_mps", most[0], 0.0, 1.0)
	_expect("body_rate_most_deg_s", most[1], 0.0, 2.0)
	var push: Vector3 = Vector3(after[0] - before[0], after[1] - before[1], after[2] - before[2]) / 10.0
	_expect("force_residual_of_weight", push.length() / AirframeSizing.GRAVITY, 0.0, 0.02)
	var twist: Vector3 = Vector3(after[3] - before[3], after[4] - before[4], after[5] - before[5]) / 10.0
	twist = (twist * rig.physics.sizing.inertia).abs()
	var q: float = (
		0.5 * AirframeSizing.SEA_LEVEL_DENSITY * rig.flight.speed * rig.flight.speed * rig.physics.sizing.area
	)
	_expect("pitch_moment_residual", twist.x / (q * rig.physics.sizing.chord), 0.0, 0.02)
	_expect("side_moment_residual", maxf(twist.y, twist.z) / (q * def.flight_profile.span), 0.0, 0.02)


func _full_speed() -> void:
	_expect_window("speed_mps", _top_speed(rig, true), "full_level_mps")


func _top_speed(p_rig: FlightRig, reports: bool) -> float:
	var pilot: Callable = func() -> ControlIntent: return p_rig.hold(0.0, 0.0, 0.0, 1.0)
	p_rig.fly(null, full_speed_seconds - 10.0, Callable(), pilot)
	var before: float = p_rig.flight.speed
	var most: Array[float] = [0.0]
	var watch: Callable = func() -> void: most[0] = maxf(most[0], absf(p_rig.flight.vertical_speed))
	p_rig.fly(null, 10.0, watch, pilot)
	if reports:
		_expect("climb_most_mps", most[0], 0.0, 1.0)
		_expect("acceleration_mps2", absf(p_rig.flight.speed - before) / 10.0, 0.0, 0.15)
	return p_rig.flight.speed


func _stall() -> void:
	var found: PackedFloat64Array = _slow_down(rig)
	var peak: float = _seed("cl_max")
	_expect("lift_peak", found[0], peak * 0.95, peak * 1.05)
	_expect_window("speed_at_peak_mps", found[1], "stall_mps")
	_expect("load_factor_at_peak", found[2], 0.9, 1.1)
	_expect("angle_at_peak_deg", found[3], 0.0, 30.0)
	_expect("lift_after_the_peak", found[4], 0.0, found[0] * 0.95)
	_expect("speed_floor_mps", found[5], 0.0, def.min_speed * 0.995)


## Slows down at 1 g until the wing gives up: lift peak, speed, load factor and angle there, the lowest lift within 4 s
## after it and the lowest speed.
func _slow_down(p_rig: FlightRig) -> PackedFloat64Array:
	var out: PackedFloat64Array = PackedFloat64Array([0.0, 0.0, 0.0, 0.0, INF, INF])
	var since: Array[float] = [0.0]
	var wheel: Array[float] = [0.0]
	var pilot: Callable = func() -> ControlIntent:
		var near: float = clampf((p_rig.flight.speed / def.min_speed - 1.0) * 2.0, 0.0, 1.0)
		# Power for the present drag less a gentle deceleration.
		var drag: float = p_rig.physics.sizing.level_drag(p_rig.flight.speed)
		var brake: float = lerpf(0.5, 1.5, near) * p_rig.physics.sizing.mass
		var needed: float = p_rig.physics.plant.lever_for(drag - brake, p_rig.flight.speed, 1.225)
		# The engine keeps running: at the idle stop of the lever it would be cut off.
		var lever: float = p_rig.lever_of(maxf(needed, PowerPlant.LEVER_STOP * 1.1))
		var out_intent: ControlIntent = p_rig.hold(0.0, 0.0, 0.0, lever)
		if since[0] > 0.0:
			out_intent.pitch = 1.0
		elif out_intent.pitch > 0.95:
			# Out of stick: the trim wheel, as in any heavy aircraft.
			wheel[0] = minf(wheel[0] + p_rig.delta * 0.3, 1.0)
		out_intent.trim = wheel[0]
		return out_intent
	var watch: Callable = func() -> void:
		var lift: float = p_rig.coefficients().x
		# The nose bobs in a held stall; four seconds after the break its later swings are no first peak any more.
		if lift > out[0] and since[0] <= 4.0:
			out[0] = lift
			out[1] = p_rig.flight.speed
			out[2] = p_rig.physics.load_factor
			out[3] = rad_to_deg(p_rig.physics.attack - p_rig.physics.sizing.incidence)
			out[4] = INF
		elif lift < out[0] * 0.97 and p_rig.flight.speed < def.min_speed * 1.3 or since[0] > 0.0:
			out[4] = minf(out[4], lift)
			since[0] += p_rig.delta
		out[5] = minf(out[5], p_rig.flight.speed)
	# The start is trimmed for the nominal mass.
	p_rig.fly(null, 5.0, Callable(), func() -> ControlIntent: return p_rig.hold(0.0, 0.0, def.cruise_speed))
	for i: int in 188:
		p_rig.fly(null, 0.5, watch, pilot)
		if since[0] > 8.0:
			break
	return out


func _roll() -> void:
	var right: float = rig.step_response(0, 1.0, 1.5)
	var left: float = rig.step_response(0, -1.0, 1.5)
	_expect_window("right_deg_s", right, "roll_rate_deg_s")
	_expect_window("left_deg_s", left, "roll_rate_deg_s")
	_expect("difference_share", absf(right - left) / maxf(right, left), 0.0, 0.1)
	_expect("surface_speed_share", _surface_speed(FlightRig.manual(1.0, 0.0), 0), 0.5, 1.001)


## Fastest movement of a control surface (0 aileron, 1 elevator, 2 rudder) after a step, as a share of its limit.
func _surface_speed(controls: ControlIntent, surface: int) -> float:
	rig.reset()
	var profile: FlightProfileDef = def.flight_profile
	var travel: PackedFloat32Array = [deg_to_rad(profile.aileron_deg), 1.0, deg_to_rad(profile.rudder_deg)]
	var last: Array[float] = [rig.physics.pack()[6 + surface]]
	var most: Array[float] = [0.0]
	rig.fly(
		controls,
		1.0,
		func() -> void:
			var now: float = rig.physics.pack()[6 + surface]
			most[0] = maxf(most[0], absf(now - last[0]) * travel[surface] / rig.delta)
			last[0] = now
	)
	return most[0] / deg_to_rad(profile.surface_rate_deg_s)


func _pitch() -> void:
	_expect_window("nose_up_deg_s", rig.step_response(1, 0.25, 1.0), "pitch_peak_deg_s_at_25pct")
	_expect("nose_down_deg_s", rig.step_response(1, -0.25, 1.0), 0.1, INF)


func _yaw() -> void:
	_expect_window("right_deg_s", rig.step_response(2, 0.25, 1.0), "yaw_peak_deg_s_at_25pct")
	_expect_window("left_deg_s", rig.step_response(2, -0.25, 1.0), "yaw_peak_deg_s_at_25pct")


func _bank_turn() -> void:
	var found: PackedFloat64Array = _steady_turn(rig)
	_expect_window("bank_deg", found[0], "bank_deg")
	_expect_window("turn_deg_s", found[1], "coordinated_turn_deg_s")
	_expect_window("load_factor", found[2], "normal_load_factor")
	_expect("speed_mps", found[3], def.cruise_speed * 0.97, def.cruise_speed * 1.03)
	_expect("climb_mps", absf(found[4]), 0.0, 1.0)
	_expect("slip_deg", absf(found[5]), 0.0, 5.0)


## Average bank, turn rate, load factor, speed, climb and slip of the reference turn.
func _steady_turn(p_rig: FlightRig) -> PackedFloat64Array:
	var bank: float = _seed("reference_bank_deg")
	return _average(
		p_rig,
		func() -> ControlIntent: return p_rig.hold(bank, 0.0, def.cruise_speed),
		40.0,
		10.0,
		func() -> PackedFloat64Array:
			var f: FlightModel = p_rig.flight
			return PackedFloat64Array(
				[
					f.bank,
					f.turn_rate,
					p_rig.physics.load_factor,
					f.speed,
					f.vertical_speed,
					rad_to_deg(p_rig.physics.slip)
				]
			)
	)


func _energy() -> void:
	rig.physics.plant.toggle()
	var begin: float = rig.energy()
	var lowest: Array[float] = [begin, 0.0]
	var watch: Callable = func() -> void:
		var now: float = rig.energy()
		lowest[1] = maxf(lowest[1], now - lowest[0])
		lowest[0] = minf(lowest[0], now)
	rig.fly(FlightRig.manual(0.0, 0.0), 4.0, watch)
	rig.fly(FlightRig.manual(0.5, 0.2), 3.0, watch)
	rig.fly(FlightRig.manual(-0.3, -0.1, 0.2), 3.0, watch)
	_expect("energy_gain_share", lowest[1] / begin, 0.0, 0.01)
	_expect("energy_left_share", rig.energy() / begin, 0.0, 0.999)


func _wind() -> void:
	var other: FlightRig = _new_rig(def)
	other.flight.wind = Vector2(10.0, 0.0)
	var most: Array[float] = [0.0, 0.0]
	for part: Vector2 in [Vector2(0.0, 0.0), Vector2(0.4, 0.1), Vector2(-0.4, 0.0), Vector2(0.0, 0.0)]:
		var controls: ControlIntent = FlightRig.manual(part.x, part.y)
		for i: int in 150:
			rig.fly(controls, rig.delta)
			other.fly(controls, rig.delta)
			most[0] = maxf(most[0], absf(rig.flight.speed - other.flight.speed))
			most[1] = maxf(most[1], _angle_between(rig.flight, other.flight))
	_expect("airspeed_difference_mps", most[0], 0.0, 0.1)
	_expect("attitude_difference_deg", most[1], 0.0, 0.1)
	var drift: Vector3 = other.flight.position - rig.flight.position
	_expect("drift_error_m", drift.distance_to(Vector3(100.0, 0.0, 0.0)), 0.0, 0.5)


static func _angle_between(a: FlightModel, b: FlightModel) -> float:
	var turn: Basis = AirframeDynamics.basis_of(a).inverse() * AirframeDynamics.basis_of(b)
	# The angle from the sum of squares; acos() of the trace is blind below 0.03 degrees.
	var across: Vector3 = Vector3(turn.y.z - turn.z.y, turn.z.x - turn.x.z, turn.x.y - turn.y.x)
	return rad_to_deg(atan2(across.length() * 0.5, (turn.x.x + turn.y.y + turn.z.z - 1.0) * 0.5))


func _assist() -> void:
	var allowed: float = 12.0 if _is_heavy() else 8.0
	for nose: float in [5.0, -5.0]:
		rig.reset()
		rig.flight.bank = 10.0
		rig.flight.pitch += nose
		var last_out: Array[float] = [0.0]
		var clock: Array[float] = [0.0]
		var jump: Array[float] = [0.0]
		var controls: Array[Vector3] = [Vector3.INF]
		rig.fly(
			FlightRig.assisted(0.0),
			20.0,
			func() -> void:
				clock[0] += rig.delta
				if absf(rig.flight.bank) > 3.0 or absf(rig.flight.vertical_speed) > 1.0:
					last_out[0] = clock[0]
				var s: PackedFloat32Array = rig.physics.pack()
				var now: Vector3 = Vector3(
					s[6] * deg_to_rad(def.flight_profile.aileron_deg),
					s[7],
					s[8] * deg_to_rad(def.flight_profile.rudder_deg)
				)
				if controls[0].is_finite():
					var moved: Vector3 = (now - controls[0]).abs()
					jump[0] = maxf(jump[0], maxf(moved.x, maxf(moved.y, moved.z)))
				controls[0] = now
		)
		var label: String = "up" if nose > 0.0 else "down"
		_expect("recovery_s_nose_%s" % label, last_out[0], 0.0, allowed)
		var most: float = deg_to_rad(def.flight_profile.surface_rate_deg_s) * rig.delta
		_expect("surface_step_share_nose_%s" % label, jump[0] / most, 0.0, 1.001)


func _state_round_trip() -> void:
	rig.fly(FlightRig.manual(0.6, 0.3, -0.2, 0.7), 0.4)
	var saved: FlightMotion = FlightMotion.of(rig.flight)
	var other: FlightRig = _new_rig(def)
	other.records = false
	other.fly(FlightRig.manual(-0.5, 0.1), 1.0)
	other.flight.set_motion(saved)
	_expect_true("restored_equals_saved", FlightMotion.of(other.flight).matches(saved, 0.0001))
	var origin: FlightRig = rig
	rig = _new_rig(def)
	rig.flight.set_motion(saved)
	var is_same: Array[bool] = [true]
	for i: int in 600:
		var controls: ControlIntent = _scripted(i)
		rig.fly(controls, rig.delta)
		origin.fly(controls, rig.delta)
		other.fly(controls, rig.delta)
		is_same[0] = is_same[0] and FlightMotion.of(rig.flight).matches(FlightMotion.of(other.flight), 0.0)
	_expect_true("same_600_ticks", is_same[0])
	_expect("way_off_the_original_m", rig.flight.position.distance_to(origin.flight.position), 0.0, 0.05)
	var broken: FlightMotion = FlightMotion.of(rig.flight)
	broken.segments = broken.segments.slice(0, SegmentDynamics.STATE_SIZE - 1)
	_expect_true("incomplete_state_refused", not SegmentDynamics.can_restore(broken))
	broken = FlightMotion.of(rig.flight)
	broken.segments[4] = NAN
	_expect_true("state_that_is_no_number_refused", not SegmentDynamics.can_restore(broken))


## A flight with changing stick, lever and assistant.
static func _scripted(tick: int) -> ControlIntent:
	var t: float = tick * FlightRig.DT
	if tick % 240 >= 180:
		return FlightRig.assisted(sin(t), cos(t * 0.7))
	return FlightRig.manual(0.5 * sin(t * 1.3), 0.25 * sin(t * 0.9), 0.2 * cos(t * 2.1), sin(t * 0.4))


func _ground() -> void:
	# A steep dive into flat ground, a flat touch, and a slope.
	var steep: PackedFloat64Array = _fly_into(null, 60.0, -def.cruise_speed * 0.5)
	var crash: GDScript = load("res://src/flight/crash_detector.gd") as GDScript
	var fatal: float = _number(crash.get_script_constant_map()["FATAL_IMPACT"])
	_expect("steep_impact_mps", steep[0], fatal, INF)
	var flat: PackedFloat64Array = _fly_into(null, 4.0, -3.0)
	_expect("flat_impact_mps", flat[0], 0.01, fatal)
	var slope: TerrainFloorDef = TerrainFloorDef.new()
	slope.cell_size = 500.0
	slope.origin = Vector2(-500.0, -1500.0)
	slope.columns = 3
	slope.heights = [300.0, 300.0, 300.0, 150.0, 150.0, 150.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	var hill: PackedFloat64Array = _fly_into(slope, 25.0, 0.0)
	_expect("slope_impact_mps", hill[0], 0.01, INF)
	_expect("deepest_below_ground_m", maxf(steep[1], maxf(flat[1], hill[1])), 0.0, 0.1)
	_expect("longest_step_share", maxf(steep[2], maxf(flat[2], hill[2])), 0.0, 1.05)
	rig.reset()
	_expect("impact_after_reset_mps", rig.flight.impact, 0.0, 0.0)


## Hardest first impact, deepest place below the ground and longest movement before the contact, as a share of the way
## that the airspeed allows. The pilot keeps the stick still.
func _fly_into(ground: TerrainFloorDef, height: float, climb: float) -> PackedFloat64Array:
	rig.reset(height)
	rig.flight.guard = false
	rig.flight.ground = ground
	rig.flight.vertical_speed = climb
	rig.settle()
	var out: PackedFloat64Array = PackedFloat64Array([0.0, 0.0, 0.0])
	var last: Array[Vector3] = [rig.flight.position]
	rig.fly(
		FlightRig.manual(0.0, 0.0),
		1400.0 / def.cruise_speed,
		func() -> void:
			var f: FlightModel = rig.flight
			out[1] = maxf(out[1], f.surface_at(f.position.x, f.position.z) - f.position.y)
			if out[0] == 0.0:
				out[0] = f.impact
				if f.impact == 0.0:
					out[2] = maxf(out[2], f.position.distance_to(last[0]) / maxf(f.speed * rig.delta, 0.01))
			last[0] = f.position
	)
	return out


func _bands() -> void:
	_fly_bands(true)


## Asks for every band up and down again with the given flight; counts the signals and looks for jumps.
func _fly_bands(is_crewed: bool) -> void:
	var bands: AltitudeBandsDef = load(BANDS_FILE) as AltitudeBandsDef
	var flight: FlightModel = FlightModel.new(def, bands)
	if is_crewed:
		var physics: SegmentDynamics = SegmentDynamics.new(def)
		flight.airframe = physics
		flight.reset(Vector2.ZERO, 0.0)
	var changed: Array[int] = [0]
	var rejected: Array[int] = [0]
	flight.band_changed.connect(func(_old: AltitudeBand.Band, _new: AltitudeBand.Band) -> void: changed[0] += 1)
	flight.band_request_rejected.connect(func(_direction: int) -> void: rejected[0] += 1)
	var way: PackedInt32Array = PackedInt32Array()
	for i: int in def.max_band - flight.band:
		way.append(1)
	for i: int in def.max_band - def.min_band:
		way.append(-1)
	var is_right: bool = true
	var jump: float = 0.0
	for direction: int in way:
		var goal: int = flight.band + direction
		var before: int = changed[0]
		for i: int in 60 * 90:
			var controls: ControlIntent = FlightRig.assisted(0.0)
			controls.altitude_request = direction if i == 0 else 0
			var height: float = flight.position.y
			flight.step(controls, FlightRig.DT)
			jump = maxf(jump, absf(flight.position.y - height) - absf(flight.vertical_speed) * FlightRig.DT)
			if not flight.is_transitioning():
				break
		is_right = is_right and flight.band == goal and changed[0] == before + 1
		if direction == 1 and goal == def.max_band or direction == -1 and goal == def.min_band:
			# One step too far.
			var refused: int = rejected[0]
			var controls: ControlIntent = FlightRig.assisted(0.0)
			controls.altitude_request = direction
			flight.step(controls, FlightRig.DT)
			is_right = is_right and rejected[0] == refused + 1 and flight.band == goal
	_expect_true("allowed_bands_reached_once_each", is_right)
	if way.is_empty():
		for direction: int in [1, -1]:
			var controls: ControlIntent = FlightRig.assisted(0.0)
			controls.altitude_request = direction
			flight.step(controls, FlightRig.DT)
		_expect("requests_refused", rejected[0], 2.0, 2.0)
	_expect("height_jump_m", jump, -INF, 0.35)
	if is_crewed and def.max_band > def.min_band:
		var controls: ControlIntent = FlightRig.assisted(0.0)
		controls.altitude_request = 1
		flight.step(controls, FlightRig.DT)
		var began: bool = flight.is_transitioning()
		flight.step(FlightRig.manual(0.0, 0.1), FlightRig.DT)
		_expect_true("request_cancelled_by_the_stick", began and not flight.is_transitioning())
	_expect("highest_band", def.max_band, _number(_baseline("max_band")), _number(_baseline("max_band")))


func _baseline(key: String) -> Variant:
	var data: Dictionary = entry["baseline"]
	return data[key]


func _replay() -> void:
	var first: PackedByteArray = _gentle(_new_rig(def))
	var second: PackedByteArray = _gentle(_new_rig(def))
	_expect_true("same_build_same_state", first == second)
	var coarse: FlightRig = FlightRig.new(def)
	coarse.physics.substeps = 2
	var fine: FlightRig = FlightRig.new(def)
	fine.physics.substeps = 4
	_gentle(coarse)
	_gentle(fine)
	_expect("position_120_240_m", coarse.flight.position.distance_to(fine.flight.position), 0.0, 0.5)
	_expect("airspeed_120_240_mps", absf(coarse.flight.speed - fine.flight.speed), 0.0, 0.2)
	_expect("attitude_120_240_deg", _angle_between(coarse.flight, fine.flight), 0.0, 0.5)


## 10 s of gentle flight; returns the hash of all states on the way.
func _gentle(p_rig: FlightRig) -> PackedByteArray:
	var hashing: HashingContext = HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	for i: int in 600:
		var t: float = i * FlightRig.DT
		p_rig.fly(FlightRig.manual(0.12 * sin(t), 0.08 * sin(t * 0.8), 0.0, 0.2), FlightRig.DT)
		var f: FlightModel = p_rig.flight
		hashing.update(PackedVector3Array([f.position, Vector3(f.heading, f.pitch, f.bank)]).to_byte_array())
		hashing.update(p_rig.physics.pack().to_byte_array())
	return hashing.finish()


func _load_and_reset() -> void:
	var other: FlightRig = _new_rig(def)
	other.records = false
	var nominal: float = _slow_down(rig)[1]
	rig.reset()
	var mass: float = rig.physics.sizing.mass
	var inertia: Vector3 = rig.physics.sizing.inertia
	rig.physics.sizing.mass *= 1.1
	rig.physics.sizing.inertia *= 1.1
	rig.settle()
	var heavy: float = _slow_down(rig)[1]
	_expect("stall_speed_ratio", heavy / maxf(nominal, 1.0), sqrt(1.1) * 0.92, sqrt(1.1) * 1.08)
	_expect_true(
		"other_aircraft_unchanged", other.physics.sizing.mass == mass and other.physics.sizing.inertia == inertia
	)
	rig.reset()
	_expect("mass_after_reset_kg", rig.physics.sizing.mass, mass, mass)
	_expect_true("inertia_after_reset", rig.physics.sizing.inertia == inertia)
	_expect("mass_kg", mass, _seed("mass_kg_effective") - 0.01, _seed("mass_kg_effective") + 0.01)


## On the level of the flight model; the scene (pool, camera, swap at the base) has its own integration tests.
func _spawn_and_swap() -> void:
	var fresh: FlightModel = _spawn(def)
	var expected: FlightMotion = FlightMotion.of(fresh)
	_expect("start_speed_mps", fresh.speed, def.cruise_speed - 0.01, def.cruise_speed + 0.01)
	_expect("start_band", fresh.band, def.start_band, def.start_band)
	var used: FlightModel = _spawn(def)
	for i: int in 300:
		used.step(_scripted(i), FlightRig.DT)
	used.reset(Vector2(120.0, -40.0), 30.0)
	_first_step(used)
	_first_step(fresh)
	_expect_true("new_life_equals_first_life", FlightMotion.of(used).matches(FlightMotion.of(fresh), 0.0))
	_expect_true("start_state_is_complete", SegmentDynamics.can_restore(expected))
	var dynamics: SegmentDynamics = fresh.airframe as SegmentDynamics
	_expect(
		"cruise_power",
		dynamics.power,
		_seed("cruise_throttle_fraction") - 0.02,
		_seed("cruise_throttle_fraction") + 0.02
	)
	# Another type for the same pilot: nothing of the old one may stay.
	var next: AircraftDef = definition("red_condor_t1" if def.id != &"red_condor_t1" else "blue_scout_t1")
	var swapped: FlightModel = FlightModel.new(next, used.bands)
	swapped.airframe = SegmentDynamics.new(next)
	swapped.reset(Vector2(120.0, -40.0), 30.0)
	var clean: FlightModel = _spawn(next)
	_first_step(swapped)
	_first_step(clean)
	_expect_true("other_type_starts_clean", FlightMotion.of(swapped).matches(FlightMotion.of(clean), 0.0))


func _first_step(flight: FlightModel) -> void:
	flight.step(FlightRig.manual(0.0, 0.0), FlightRig.DT)


static func _spawn(p_def: AircraftDef) -> FlightModel:
	var flight: FlightModel = FlightModel.new(p_def, load(BANDS_FILE) as AltitudeBandsDef)
	flight.airframe = SegmentDynamics.new(p_def)
	flight.reset(Vector2(120.0, -40.0), 30.0)
	return flight


# ---- S: character of a type ----------------------------------------------------------------------------------------


## Figures of `id` in the common tests: top speed, reference turn rate and radius, roll and pitch peak.
func _figures_of(id: String) -> Dictionary:
	if _figures.has(id):
		return _figures[id]
	var cases: FlightCases = FlightCases.new(definition(id), all_entries()[id])
	var test: FlightRig = FlightRig.new(cases.def)
	var out: Dictionary = {
		"roll": test.step_response(0, 1.0, 1.5),
		"pitch": test.step_response(1, 0.25, 1.0),
	}
	test.reset()
	out["top"] = cases._top_speed(test, false)
	test.reset()
	var turn: PackedFloat64Array = cases._steady_turn(test)
	out["turn"] = turn[1]
	out["radius"] = turn[3] / deg_to_rad(maxf(turn[1], 0.01))
	_figures[id] = out
	return out


func _figure(id: String, key: String) -> float:
	return _number(_figures_of(id)[key])


## Entries of the specification by id.
static func all_entries() -> Dictionary[String, Dictionary]:
	if _entries.is_empty():
		var source: Dictionary = JSON.parse_string(
			FileAccess.get_file_as_string("res://tests/fixtures/flight/fdm_balance_profiles_v1.json")
		)
		for list: String in ["aircraft", "drones"]:
			var items: Array = source[list]
			for item: Dictionary in items:
				var id: String = item["id"]
				_entries[id] = item
	return _entries


func _sister(kind: String) -> String:
	return ("blue_" if def.team == Team.Faction.BLUE else "red_") + kind


func _other_side() -> String:
	var id: String = def.id
	return "red_" + id.trim_prefix("blue_") if def.team == Team.Faction.BLUE else "blue_" + id.trim_prefix("red_")


## `mine` of this aircraft is larger than that of `id`.
func _expect_more(key: String, id: String) -> void:
	_expect("%s_over_%s" % [key, id], _figure(def.id, key) / _figure(id, key), 1.0001, INF)


func _low_speed() -> void:
	var fast: float = rig.step_response(0, 0.5, 1.5)
	var slow_speed: float = def.min_speed * 1.15
	rig.reset()
	var pilot: Callable = func() -> ControlIntent: return rig.hold(0.0, 0.0, slow_speed)
	rig.fly(null, 40.0, Callable(), pilot)
	_expect("slow_flight_mps", rig.flight.speed, slow_speed * 0.97, slow_speed * 1.03)
	var elevator: float = rig.physics.pack()[7]
	var profile: FlightProfileDef = def.flight_profile
	_expect("elevator_deg", rad_to_deg(elevator), -profile.elevator_up_deg + 0.1, profile.elevator_down_deg - 0.1)
	var most: Array[float] = [0.0]
	var roll_in: Callable = func() -> ControlIntent:
		var controls: ControlIntent = rig.hold(0.0, 0.0, slow_speed)
		controls.steer.x = 0.5
		return controls
	rig.fly(null, 1.5, func() -> void: most[0] = maxf(most[0], rig.rates().x), roll_in)
	_expect("roll_share_of_cruise", most[0] / fast, 0.2, 0.95)


func _cruise_tiers() -> void:
	for tier: int in range(1, def.tier):
		_expect_more("top", _sister("scout_t%d" % tier))
		_expect(
			"turn_below_t%d" % tier, _figure(def.id, "turn") / _figure(_sister("scout_t%d" % tier), "turn"), 0.0, 0.9999
		)
	var other: String = _other_side()
	var is_red: bool = def.team == Team.Faction.RED
	_expect(
		"top_against_%s" % other,
		_figure(def.id, "top") / _figure(other, "top"),
		1.0001 if is_red else 0.0,
		INF if is_red else 0.9999
	)
	_expect(
		"turn_against_%s" % other,
		_figure(def.id, "turn") / _figure(other, "turn"),
		0.0 if is_red else 1.0001,
		0.9999 if is_red else INF
	)


func _gentle_roll() -> void:
	for tier: int in [1, 2, 3]:
		var scout: String = _sister("scout_t%d" % tier)
		_expect("roll_against_%s" % scout, _figure(def.id, "roll") / _figure(scout, "roll"), 0.0, 0.9999)
	for key: String in ["roll", "pitch", "top", "turn"]:
		_expect("%s_against_%s" % [key, _other_side()], _figure(def.id, key) / _figure(_other_side(), key), 0.97, 1.03)
	_assist()


func _axis_feel() -> void:
	var fighter: String = _sister("fighter_t1")
	_expect("goshawk_turn", _figure(_sister("goshawk_t1"), "turn") / _figure(fighter, "turn"), 1.0001, INF)
	_expect("falcon_turn", _figure(_sister("falcon_t1"), "turn") / _figure(fighter, "turn"), 0.0, 0.9999)
	_expect("goshawk_roll", _figure(_sister("goshawk_t1"), "roll") / _figure(fighter, "roll"), 1.0001, INF)
	_expect("falcon_roll", _figure(_sister("falcon_t1"), "roll") / _figure(fighter, "roll"), 1.0001, INF)
	for axis: int in 3:
		var size: float = 0.25
		for side: float in [size, -size]:
			_expect("axis_%d_follows_%+.2f" % [axis, side], rig.step_response(axis, side, 1.0), 0.1, INF)


func _engine_lag() -> void:
	# Lever positions that belong to 20 and 80 % power.
	rig.fly(FlightRig.manual(0.0, 0.0, 0.0, rig.lever_of(0.2)), 8.0 * def.flight_profile.spool_time)
	_expect("power_before", rig.physics.power, 0.19, 0.21)
	var clock: Array[float] = [0.0, INF]
	rig.fly(
		FlightRig.manual(0.0, 0.0, 0.0, rig.lever_of(0.8)),
		6.0 * def.flight_profile.spool_time,
		func() -> void:
			clock[0] += rig.delta
			if is_inf(clock[1]) and rig.physics.power >= 0.2 + 0.6 * (1.0 - exp(-1.0)):
				clock[1] = clock[0]
	)
	var lag: float = _seed("engine_lag_s")
	_expect("time_to_63_percent_s", clock[1], lag * 0.85, lag * 1.15)
	var before: float = rig.flight.speed
	rig.fly(FlightRig.manual(0.0, 0.0, 0.0, -1.0), rig.delta)
	_expect("speed_step_of_idle_mps", absf(rig.flight.speed - before), 0.0, 0.5)
	_expect(
		"tier_3_over_tier_2", _figure(_sister("fighter_t3"), "top") / _figure(_sister("fighter_t2"), "top"), 1.0001, INF
	)


func _stall_and_drag() -> void:
	for kind: String in ["fighter_t1", "fighter_t2", "fighter_t3", "falcon_t1", "goshawk_t1"]:
		_expect("radius_against_%s" % kind, _figure(def.id, "radius") / _figure(_sister(kind), "radius"), 0.0, 0.9999)
	var found: PackedFloat64Array = _slow_down(rig)
	_expect("lift_after_the_peak", found[4], 0.0, found[0] * 0.95)
	rig.fly(FlightRig.assisted(0.0), 15.0)
	_expect("stall_left_after_recovery", maxf(rig.physics.stall_left, rig.physics.stall_right), 0.0, 0.05)
	_expect("bank_after_recovery_deg", absf(rig.flight.bank), 0.0, 3.0)
	_expect("climb_after_recovery_mps", absf(rig.flight.vertical_speed), 0.0, 1.0)


func _load_and_inertia() -> void:
	var light: float = _first_roll(1.0)
	var heavy: float = _first_roll(1.3)
	_expect("roll_acceleration_ratio", heavy / light, 1.0 / 1.3 * 0.95, 1.0 / 1.3 * 1.05)
	_load_and_reset()


## Roll rate after the first tick of the same aileron with the inertia multiplied by `share`.
func _first_roll(share: float) -> float:
	rig.reset()
	rig.physics.sizing.inertia *= share
	rig.fly(FlightRig.manual(1.0, 0.0), rig.delta * 2.0)
	return rig.rates().x


func _slow_response() -> void:
	var fighter: String = _sister("fighter_t3")
	for key: String in ["roll", "pitch"]:
		_expect("%s_against_%s" % [key, fighter], _figure(def.id, key) / _figure(fighter, key), 0.0, 0.9999)
	for tier: int in [1, 2]:
		_expect_more("top", _sister("bomber_t%d" % tier))
	_bands()


func _light_bomber() -> void:
	for tier: int in [1, 2, 3]:
		_expect_more("turn", _sister("bomber_t%d" % tier))
	_expect_more("turn", _sister("condor_t1"))
	var scout: AircraftDef = definition(_sister("scout_t3"))
	_expect_true("own_profile", def.flight_profile != scout.flight_profile and def.flight_profile.aircraft_id == def.id)
	_expect_true("own_name", def.name_key != scout.name_key)


func _wide_turn() -> void:
	for id: String in all_entries():
		var other: AircraftDef = definition(id)
		if other.is_drone or id.contains("condor"):
			continue
		_expect("top_against_%s" % id, _figure(def.id, "top") / _figure(id, "top"), 0.0, 0.9999)
	for kind: String in ["bomber_t1", "bomber_t2", "bomber_t3", "kestrel_t1"]:
		_expect_more("radius", _sister(kind))
	_expect_window("roll_deg_s", _figure(def.id, "roll"), "roll_rate_deg_s")
	_expect_window("pitch_deg_s", _figure(def.id, "pitch"), "pitch_peak_deg_s_at_25pct")


# ---- D: drones keep the simple flight ------------------------------------------------------------------------------


func _drone_resource() -> void:
	_expect_true("is_drone", def.is_drone and def.drone != null)
	_expect("errors_in_the_resource", def.validate().size() + def.drone.validate().size(), 0.0, 0.0)
	_expect_true("no_crewed_profile", def.airframe == null and def.flight_profile == null)


func _drone_flight() -> FlightModel:
	var flight: FlightModel = FlightModel.new(def, load(BANDS_FILE) as AltitudeBandsDef)
	flight.reset(Vector2.ZERO, 0.0)
	return flight


func _drone_motion() -> void:
	var flight: FlightModel = _drone_flight()
	_expect_true("simple_flight", flight.airframe == null)
	var slowest: float = INF
	var fastest: float = 0.0
	var hardest: float = 0.0
	for lever: float in [1.0, -1.0, 0.0]:
		for side: float in [1.0, -1.0]:
			for i: int in 600:
				flight.step(FlightRig.assisted(side, lever), FlightRig.DT)
				slowest = minf(slowest, flight.speed)
				fastest = maxf(fastest, flight.speed)
				hardest = maxf(hardest, absf(flight.turn_rate) / def.turn_rate_limit(flight.speed))
	var low: float = _number(_baseline("min_speed"))
	var high: float = _number(_baseline("max_speed"))
	_expect("slowest_mps", slowest, low - 0.001, low + 0.5)
	_expect("fastest_mps", fastest, high - 0.5, high + 0.001)
	_expect("turn_share_of_limit", hardest, 0.95, 1.001)
	_expect(
		"cruise_mps", flight.speed, _number(_baseline("cruise_speed")) - 0.1, _number(_baseline("cruise_speed")) + 0.1
	)


func _drone_bands() -> void:
	_expect("lowest_band", def.min_band, _number(_baseline("min_band")), _number(_baseline("min_band")))
	_fly_bands(false)


func _drone_replay() -> void:
	var first: PackedByteArray = _drone_hash(_drone_flight())
	var used: FlightModel = _drone_flight()
	_drone_hash(used)
	used.reset(Vector2.ZERO, 0.0)
	_expect_true("reset_flies_the_same", _drone_hash(used) == first)
	_expect_true("replay_flies_the_same", _drone_hash(_drone_flight()) == first)


func _drone_hash(flight: FlightModel) -> PackedByteArray:
	var hashing: HashingContext = HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	for i: int in 1200:
		var controls: ControlIntent = FlightRig.assisted(sin(i * 0.013), cos(i * 0.007))
		controls.altitude_request = 1 if i == 100 else (-1 if i == 700 else 0)
		flight.step(controls, FlightRig.DT)
		hashing.update(
			PackedVector3Array([flight.position, Vector3(flight.heading, flight.speed, flight.bank)]).to_byte_array()
		)
	return hashing.finish()
