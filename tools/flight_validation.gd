# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Test flights of the segment physics (M8-83, M8-86, docs/17-flight-physics.md §7): all aircraft fly the same steps
## by hand, and what the equations give is compared with what an aircraft of its kind does. Used by
## `tools/flight_report.gd` and the unit tests.
class_name FlightValidation
extends RefCounted

const DT: float = 1.0 / 60.0
const START_HEIGHT: float = 300.0
const COLUMNS: PackedStringArray = [
	"test",
	"time_s",
	"step_s",
	"aircraft",
	"mass_kg",
	"x",
	"height",
	"z",
	"heading",
	"pitch",
	"bank",
	"airspeed",
	"climb",
	"attack_deg",
	"slip_deg",
	"rate_pitch",
	"rate_yaw",
	"rate_roll",
	"stick_pitch",
	"stick_roll",
	"pedals",
	"trim",
	"aileron",
	"elevator_rad",
	"rudder",
	"load_factor",
	"power",
	"stall_left",
	"stall_right",
	"thrust",
	"rpm",
]


## One measured value and the range it has to be in.
class Finding:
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
		return value >= lowest and value <= highest


## Full power before the pull of a loop from cruising speed (s).
const RUN_UP_S: float = 8.0

var def: AircraftDef
var flight: FlightModel
var physics: SegmentDynamics
var findings: Array[Finding] = []
## Rows of COLUMNS, one per tick, when `records` is set.
var records: bool = false
var telemetry: Array[PackedStringArray] = []

var _bands: AltitudeBandsDef = _high_bands()
var _test: String = ""


func _init(p_def: AircraftDef) -> void:
	def = p_def


## Bands high above the test flights: the ceiling of a mission would end the lift.
static func _high_bands() -> AltitudeBandsDef:
	var bands: AltitudeBandsDef = AltitudeBandsDef.new()
	bands.low_height = 30.0
	bands.mid_height = 4100.0
	bands.high_height = 4200.0
	return bands


## All test flights, flown by hand: nothing but the stick moves the controls.
func run() -> Array[Finding]:
	findings = []
	_level()
	_roll()
	_pull()
	_release()
	_yaw()
	_loop()
	_slow_flight()
	_engine()
	_revolutions()
	_stall_and_spin()
	_trim()
	_loads()
	_steps()
	return findings


## The aircraft in trimmed flight at `speed` (0 = cruising speed), high above the ground and without wind. `speed` is
## the felt one, as an airspeed indicator shows it: high up the aircraft flies faster at the same pressure (`HighAir`).
func start(test: String, speed: float = 0.0, height: float = START_HEIGHT) -> void:
	_test = test
	flight = FlightModel.new(def, _bands)
	physics = SegmentDynamics.new(def)
	physics.has_fixed_trim = true
	flight.airframe = physics
	flight.guard = false
	flight.reset(Vector2.ZERO, 0.0)
	flight.speed = (speed if speed > 0.0 else def.cruise_speed) * physics.speed_share(height)
	_place(height)


func _place(height: float) -> void:
	flight.position.y = height
	flight.anchor_height = height
	physics.reset()
	physics.take_attitude(flight)


## `lever` -1 = no power, 0 = cruising power, +1 = full power.
static func intent(roll: float, pitch: float, lever: float = 0.0, yaw: float = 0.0) -> ControlIntent:
	var out: ControlIntent = ControlIntent.new()
	out.assist = false
	out.by_hand = true
	out.steer = Vector2(roll, lever)
	out.pitch = pitch
	out.yaw = yaw
	return out


## Flies `seconds`; `watch` is called after every tick.
func fly(controls: ControlIntent, seconds: float, watch: Callable = Callable()) -> void:
	for i: int in roundi(seconds / DT):
		flight.step(controls, DT)
		if records:
			telemetry.append(_row(controls))
		if watch.is_valid():
			watch.call()


## Turns the engine switch.
func switch_engine(lever: float = 0.0) -> void:
	var key: ControlIntent = intent(0.0, 0.0, lever)
	key.engine_switch = true
	fly(key, DT)


## Heavy aircraft have neither the speed nor the strength for a loop.
static func can_loop(aircraft: AircraftDef) -> bool:
	return aircraft.airframe.propellers == 1 and aircraft.role != AircraftDef.Role.BOMBER


func _add(name: String, value: float, lowest: float, highest: float) -> void:
	findings.append(Finding.new(name, value, lowest, highest))


func _level() -> void:
	start("level")
	fly(intent(0.0, 0.0), 20.0)
	_add("level: height kept (m)", flight.position.y - START_HEIGHT, -30.0, 30.0)
	_add("level: speed / cruise", flight.speed / def.cruise_speed, 0.93, 1.07)
	_add("level: bank (deg)", absf(flight.bank), 0.0, 6.0)


func _roll() -> void:
	start("roll step")
	var fastest: Array[float] = [0.0]
	fly(intent(1.0, 0.0), 1.0, func() -> void: fastest[0] = maxf(fastest[0], physics.roll_rate))
	_add("roll: rate (deg/s)", fastest[0], 10.0, 130.0)


## No aircraft of its size turns faster than its wing allows: the turns of the arcade flight must not come back.
func _pull() -> void:
	start("pull step")
	var best: Array[float] = [0.0, 0.0]
	fly(
		intent(0.0, 1.0, 1.0),
		1.5,
		func() -> void:
			best[0] = maxf(best[0], rad_to_deg(physics.path_turn(flight).length()))
			best[1] = maxf(best[1], physics.load_factor)
	)
	_add("pull: turn at cruise (deg/s)", best[0], 5.0, 45.0)
	_add("pull: g / limit of the wing", best[1] / physics.sizing.load_limit, 0.6, 1.15)


## Stick released after a turn and a pull: the motion has to die out by itself.
func _release() -> void:
	start("release")
	fly(intent(0.6, 0.4), 0.8)
	fly(intent(0.0, 0.0), 2.0)
	var swing: Array[float] = [0.0]
	fly(intent(0.0, 0.0), 1.0, func() -> void: swing[0] = maxf(swing[0], absf(physics.roll_rate)))
	_add("release: rest of the roll (deg/s)", swing[0], 0.0, 10.0)


func _yaw() -> void:
	start("yaw step")
	fly(intent(0.0, 0.0, 0.0, 1.0), 1.5)
	_add("yaw: slip of full rudder (deg)", -rad_to_deg(physics.slip), 3.0, 30.0)
	_add("yaw: bank that follows (deg)", flight.bank, 0.5, 120.0)


## The pull of a key held until the circle is closed, from the top speed and the way a mission starts it: at cruising
## speed, then full power for some seconds. Nobody touches ailerons and pedals: the loop has to stay in its plane.
func _loop() -> void:
	if not can_loop(def):
		return
	start("loop", def.max_speed)
	fly(intent(0.0, 0.0, 1.0), 0.5)
	_pull_through("loop")
	start("loop from cruise")
	fly(intent(0.0, 0.0, 1.0), RUN_UP_S)
	_pull_through("loop from cruise")


func _pull_through(test: String) -> void:
	var wing: Vector3 = physics.wing()
	var slowest: Array[float] = [INF, 0.0, 0.0]
	var pull: ControlIntent = intent(0.0, 0.0, 1.0)
	var watch: Callable = func() -> void:
		pull.pitch = lerpf(pull.pitch, ControlIntent.PULL_BY_HAND, 0.12)
		slowest[2] = maxf(slowest[2], maxf(physics.stall_left, physics.stall_right))
		if flight.speed < slowest[0]:
			slowest[0] = flight.speed
			slowest[1] = rad_to_deg(asin(clampf(physics.wing().y, -1.0, 1.0)))
	for i: int in 30:
		fly(pull, 1.0, watch)
		if physics.loops_flown > 0:
			break
	_add(test + ": circles closed", physics.loops_flown, 1.0, 1.0)
	_add(test + ": wing at the top (deg)", absf(slowest[1]), 0.0, 12.0)
	_add(test + ": axis turned by (deg)", rad_to_deg(acos(clampf(wing.dot(physics.wing()), -1.0, 1.0))), 0.0, 14.0)
	_add(test + ": separated flow", slowest[2], 0.0, 0.45)


## Lever at zero and the height held with the stick: all the drag has to be paid with speed.
func _slow_flight() -> void:
	start("no power, level")
	var hold: ControlIntent = intent(0.0, 0.0, -1.0)
	var height: float = flight.position.y
	var from: float = flight.speed
	var watch: Callable = func() -> void:
		var climb: float = clampf((height - flight.position.y) * 0.5, -3.0, 3.0) - flight.vertical_speed
		hold.pitch = clampf(hold.pitch + climb * 0.02 * DT + climb * 0.0015, -1.0, 0.6)
		hold.steer.x = clampf(-flight.bank * 0.03 - physics.roll_rate * 0.02, -1.0, 1.0)
	fly(hold, 6.0, watch)
	_add("no power, level: speed lost in 6 s (%)", (1.0 - flight.speed / from) * 100.0, 5.0, 45.0)
	if physics.plant.is_jet:
		return
	fly(hold, 6.0, watch)
	_add("no power, level: propeller (rpm)", physics.plant.rpm(), 0.0, 400.0)


## Lever at zero, switch off, glide, start again.
func _engine() -> void:
	start("lever at zero")
	fly(intent(0.0, 0.0, -1.0), 6.0)
	_add("lever at zero: power (%)", physics.power * 100.0, 0.0, 1.0)
	start("glide", 0.0, 1500.0)
	switch_engine()
	fly(intent(0.0, 0.0), 10.0)
	_add("engine off: thrust (N)", physics.plant.thrust, -INF, 0.0)
	var from: Vector3 = flight.position
	var slow: Array[float] = [INF]
	var gliding: ControlIntent = intent(0.0, 0.0)
	fly(
		gliding,
		40.0,
		func() -> void:
			slow[0] = minf(slow[0], flight.felt_speed)
			# The pilot keeps the wings level; the fixed tabs belong to the engine at cruising power.
			gliding.steer.x = clampf(-flight.bank * 0.03 - physics.roll_rate * 0.02, -1.0, 1.0)
	)
	var way: Vector3 = flight.position - from
	_add("glide: way for each metre of height", Vector2(way.x, way.z).length() / maxf(-way.y, 0.1), 4.0, 25.0)
	_add("glide: slowest / stalling speed", slow[0] / def.min_speed, 1.02, 3.0)
	_glide_from_cruise()
	_catch()
	start("start", 0.0, 1500.0)
	switch_engine()
	fly(intent(0.0, 0.0), 15.0)
	switch_engine()
	var seconds: Array[float] = [0.0]
	fly(intent(0.0, 0.0), 10.0, func() -> void: seconds[0] += DT * float(not physics.plant.is_running()))
	_add("start: time (s)", seconds[0], 0.2, 8.0)
	_add("start: power / cruising power", physics.power / physics.cruise_power(), 0.95, 1.05)


## Engine off in cruising flight, hands off (M8-88): the aircraft gets slower at once and sinks, and the nose that
## falls hardly makes it faster than it was under power. Several engines feather: that aircraft may gain a little.
func _glide_from_cruise() -> void:
	start("engine cut", 0.0, 1000.0)
	var from: float = def.cruise_speed
	switch_engine()
	fly(intent(0.0, 0.0), 5.0)
	var has_brake: bool = def.airframe.propellers == 1 and not physics.plant.is_jet
	_add("engine cut: speed after 5 s / before", flight.felt_speed / from, 0.6, 0.93 if has_brake else 0.985)
	var most: Array[float] = [0.0]
	fly(intent(0.0, 0.0), 40.0, func() -> void: most[0] = maxf(most[0], flight.felt_speed))
	_add("engine cut: fastest later / before", most[0] / from, 0.6, 1.02 if has_brake else 1.12)
	_add("engine cut: height lost in 45 s (m)", 1000.0 - flight.position.y, 100.0, 900.0)


## Full power out of a slow glide with the engine off (M8-88).
func _catch() -> void:
	start("catch", def.min_speed * 1.25, 1000.0)
	switch_engine()
	fly(intent(0.0, 0.0), 6.0)
	switch_engine()
	var weight: float = physics.plant.weight()
	var is_jet: bool = physics.plant.is_jet
	fly(intent(0.0, 0.0, 1.0), 4.0 if is_jet else 2.0)
	_add("full power: thrust / weight soon after", physics.plant.thrust / weight, 0.2, 2.0)


## The propeller answers to the power and to the airspeed.
func _revolutions() -> void:
	start("idle")
	# Just off the idle stop, at which the engine would be cut off.
	fly(intent(0.0, 0.0, -0.95), 5.0)
	var idle: float = physics.plant.rpm()
	start("full")
	fly(intent(0.0, 0.0, 1.0), 5.0)
	_add("revolutions: full power / idle", physics.plant.rpm() / idle, 1.15, 4.0)
	if def.airframe.propellers > 1:
		start("feathered")
		switch_engine()
		fly(intent(0.0, 0.0), 12.0)
		_add("revolutions: feathered / highest", physics.plant.spin, 0.0, 0.05)
		return
	var turning: Array[float] = []
	for speed: float in [def.min_speed * 1.15, def.max_speed]:
		start("windmill", speed)
		switch_engine()
		fly(intent(0.0, 0.0), 5.0)
		turning.append(physics.plant.rpm())
	_add("revolutions: engine off, slow (rpm)", turning[0], 0.0, 100.0 if not physics.plant.is_jet else INF)
	# A standing propeller lies across the wind and may stay so at any speed (M8-88).
	_add("revolutions: engine off, fast - slow (rpm)", turning[1] - turning[0], 0.0, INF)


## Slows down, pulls over the critical angle, holds the spin and ends it: opposite rudder until the rotation stops,
## stick a little forward, then hands off. A heavy aircraft needs the trim wheel to get that slow, and hardly turns.
func _stall_and_spin() -> void:
	var is_heavy: bool = def.airframe.propellers > 1 or def.role == AircraftDef.Role.BOMBER
	start("stall", 0.0, 1500.0)
	_slow_down(is_heavy)
	var most: Array[float] = [0.0]
	var full: ControlIntent = intent(0.0, 1.0, -1.0)
	full.trim = float(is_heavy)
	fly(full, 3.0, func() -> void: most[0] = maxf(most[0], maxf(physics.stall_left, physics.stall_right)))
	_add("stall: separated flow", most[0], 0.15 if is_heavy else 0.4, 1.01)
	start("spin", 0.0, 1500.0)
	_slow_down(is_heavy)
	var turned: Array[float] = [0.0]
	full.yaw = 1.0
	fly(full, 5.0, func() -> void: turned[0] += physics.pack()[4] * DT)
	_add("spin: yaw to the side of the rudder (rad)", -turned[0], 0.2 if is_heavy else 0.7, 40.0)
	var height: float = flight.position.y
	var ended: Array[float] = [INF, 0.0]
	var recovery: ControlIntent = intent(0.0, -0.5, -1.0, -1.0)
	fly(
		recovery,
		8.0,
		func() -> void:
			ended[1] += DT
			if physics.pack()[4] >= 0.0:
				recovery.yaw = 0.0
				recovery.pitch = 0.0
			if not physics.is_stalled(flight) and absf(physics.roll_rate) < 30.0:
				ended[0] = minf(ended[0], ended[1])
	)
	_add("spin: recovered after (s)", ended[0], 0.0, 5.0)
	_add("spin: height for the recovery (m)", height - flight.position.y, -50.0, 700.0)


func _slow_down(is_heavy: bool) -> void:
	var slowing: ControlIntent = intent(0.0, 0.3, -1.0)
	slowing.trim = float(is_heavy)
	fly(slowing, 5.0)


func _trim() -> void:
	start("trim")
	var trimmed: ControlIntent = intent(0.0, 0.0)
	trimmed.trim = 0.4
	fly(trimmed, 3.0)
	_add("trim: nose up (deg)", flight.pitch, 1.0, 85.0)


## Mass, centre of gravity and air density must act through the equations: nothing in the results is written down.
func _loads() -> void:
	start("mass")
	var lift: float = _hardest_turn()
	start("mass + 20 %")
	physics.sizing.mass *= 1.2
	physics.sizing.inertia *= 1.2
	physics.take_attitude(flight)
	_add("mass + 20 %: turn / turn before", _hardest_turn() / lift, 0.55, 0.95)
	start("balance ahead")
	# Centre of gravity 5 % of the chord further ahead and nobody trims: the nose falls.
	var before: float = flight.pitch
	physics.sizing.wing_ahead -= 0.05 * physics.sizing.chord
	fly(intent(0.0, 0.0), 2.0)
	_add("balance 5 % ahead: pitch change in 2 s (deg)", flight.pitch - before, -60.0, -0.5)
	start("altitude", 0.0, 1600.0)
	fly(intent(0.0, 0.0), DT * 2.0)
	var high: float = physics.attack
	start("sea level", 0.0, 50.0)
	fly(intent(0.0, 0.0), DT * 2.0)
	_add("1600 m: angle of attack / at 50 m", high / physics.attack, 0.9, 1.1)


## The same figures with twice the simulation rate: the result may not depend on the step.
func _steps() -> void:
	start("step 1/60 s")
	_figures(DT)
	var coarse: Vector3 = flight.position
	start("step 1/120 s")
	_figures(DT * 0.5)
	_add("half step: place after 6 s (m)", coarse.distance_to(flight.position), 0.0, 8.0)


func _figures(delta: float) -> void:
	_fly_steps(intent(0.6, 0.0), 1.0, delta)
	_fly_steps(intent(0.0, 0.4, 1.0), 2.0, delta)
	_fly_steps(intent(0.0, 0.0, 1.0), 3.0, delta)


func _fly_steps(controls: ControlIntent, seconds: float, delta: float) -> void:
	for i: int in roundi(seconds / delta):
		flight.step(controls, delta)


func _hardest_turn() -> float:
	var best: Array[float] = [0.0]
	fly(intent(0.0, 0.6), 1.0, func() -> void: best[0] = maxf(best[0], physics.path_turn(flight).length()))
	return best[0]


func _row(controls: ControlIntent) -> PackedStringArray:
	var s: PackedFloat32Array = physics.pack()
	var row: PackedStringArray = PackedStringArray([_test])
	row.append("%.4f" % (flight.ticks * DT))
	row.append("%.6f" % (DT / SegmentDynamics.SUBSTEPS))
	row.append(String(def.id))
	for value: float in [
		physics.sizing.mass,
		flight.position.x,
		flight.position.y,
		flight.position.z,
		flight.heading,
		flight.pitch,
		flight.bank,
		flight.speed,
		flight.vertical_speed,
		rad_to_deg(physics.attack),
		rad_to_deg(physics.slip),
		s[3],
		s[4],
		s[5],
		controls.pitch,
		controls.steer.x,
		controls.yaw,
		controls.trim,
		s[6],
		s[7],
		s[8],
		physics.load_factor,
		physics.power,
		physics.stall_left,
		physics.stall_right,
		physics.plant.thrust,
		physics.plant.rpm(),
	]:
		row.append("%.4f" % value)
	return row
