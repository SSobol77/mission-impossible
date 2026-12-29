# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Test flights of the segment physics (M8-83, docs/17-flight-physics.md §7): every aircraft flies the same steps, and
## what the equations give is compared with its performance sheet. Used by `tools/flight_report.gd` and the unit tests.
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


## All test flights. The physics is measured first without help, then with the assistant.
func run() -> Array[Finding]:
	findings = []
	_level()
	_speeds()
	_roll()
	_pull()
	_release()
	_yaw()
	_stall_and_spin()
	_by_hand()
	_assistant()
	_loads()
	_steps()
	return findings


## The aircraft in trimmed flight at cruising speed, high above the ground and without wind.
func start(test: String) -> void:
	_test = test
	flight = FlightModel.new(def, _bands)
	physics = SegmentDynamics.new(def)
	flight.airframe = physics
	flight.reset(Vector2.ZERO, 0.0)
	_place(START_HEIGHT)


func _place(height: float) -> void:
	flight.position.y = height
	flight.anchor_height = height
	physics.reset()
	physics.take_attitude(flight)


static func intent(roll: float, pitch: float, throttle: float = 0.0, yaw: float = 0.0) -> ControlIntent:
	var out: ControlIntent = ControlIntent.new()
	out.assist = false
	out.steer = Vector2(roll, throttle)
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


func _add(name: String, value: float, lowest: float, highest: float) -> void:
	findings.append(Finding.new(name, value, lowest, highest))


func _level() -> void:
	start("level")
	fly(intent(0.0, 0.0), 20.0)
	_add("level: height kept (m)", flight.position.y - START_HEIGHT, -4.0, 4.0)
	_add("level: speed / cruise", flight.speed / def.cruise_speed, 0.97, 1.03)
	_add("level: slip (deg)", absf(rad_to_deg(physics.slip)), 0.0, 0.5)


func _speeds() -> void:
	start("full power")
	fly(intent(0.0, 0.0, 1.0), 60.0)
	_add("full power: speed / top speed", flight.speed / def.max_speed, 0.95, 1.05)
	start("slow")
	fly(intent(0.0, 0.0, -1.0), 60.0)
	_add("lever back: speed / slowest", flight.speed / def.min_speed, 0.9, 1.12)
	_add("lever back: separated flow", maxf(physics.stall_left, physics.stall_right), 0.0, 0.3)


func _roll() -> void:
	start("roll step")
	var fastest: Array[float] = [0.0, INF]
	var tick: Array[int] = [0]
	fly(
		intent(1.0, 0.0),
		1.0,
		func() -> void:
			tick[0] += 1
			fastest[0] = maxf(fastest[0], physics.roll_rate)
			if physics.roll_rate > def.roll_rate * 0.63:
				fastest[1] = minf(fastest[1], tick[0] * DT)
	)
	_add("roll: rate / sheet", fastest[0] / def.roll_rate, 0.85, 1.15)
	_add("roll: time to 63 % (s)", fastest[1], 0.03, 0.6)


func _pull() -> void:
	start("pull step")
	var best: Array[float] = [0.0, 0.0]
	fly(
		intent(0.0, SegmentDynamics.BUFFET_STICK, 1.0),
		1.5,
		func() -> void:
			best[0] = maxf(best[0], physics.path_turn(flight).length() * flight.speed)
			best[1] = maxf(best[1], physics.load_factor)
	)
	var sheet: float = deg_to_rad(def.max_turn_rate) * def.cruise_speed
	_add("pull: turn at cruise / sheet", best[0] / sheet, 0.75, 1.15)
	_add("pull: g / limit of the wing", best[1] / physics.sizing.load_limit, 0.75, 1.1)


## Stick released after a turn and a pull: the motion has to die out by itself.
func _release() -> void:
	start("release")
	fly(intent(0.6, 0.6), 0.8)
	fly(intent(0.0, 0.0), 2.0)
	var swing: Array[float] = [0.0]
	fly(intent(0.0, 0.0), 1.0, func() -> void: swing[0] = maxf(swing[0], absf(physics.roll_rate)))
	_add("release: rest of the roll (deg/s)", swing[0], 0.0, 6.0)


func _yaw() -> void:
	start("yaw step")
	fly(intent(0.0, 0.0, 0.0, 1.0), 1.5)
	_add("yaw: slip of full rudder (deg)", -rad_to_deg(physics.slip), 4.0, 22.0)
	_add("yaw: bank that follows (deg)", flight.bank, 0.5, 120.0)


## Slows down, pulls over the critical angle, holds the spin and ends it with neutral stick and opposite rudder.
func _stall_and_spin() -> void:
	start("stall")
	_place(2500.0)
	fly(intent(0.0, 0.0, -1.0), 10.0)
	var most: Array[float] = [0.0]
	fly(
		intent(0.0, 1.0, -1.0),
		1.5,
		func() -> void: most[0] = maxf(most[0], maxf(physics.stall_left, physics.stall_right))
	)
	_add("stall: separated flow", most[0], 0.45, 1.01)
	start("spin")
	_place(2500.0)
	fly(intent(0.0, 0.0, -1.0), 10.0)
	var turned: Array[float] = [0.0]
	var spinning: Array[float] = [0.0]
	fly(
		intent(0.0, 1.0, -1.0, 1.0),
		5.0,
		func() -> void:
			turned[0] += physics.pack()[4] * DT
			spinning[0] += DT if absf(physics.stall_left - physics.stall_right) > 0.3 else 0.0
	)
	_add("spin: asymmetric stall (s)", spinning[0], 1.5, 5.1)
	_add("spin: yaw to the side of the rudder (rad)", -turned[0], 0.8, 40.0)
	var height: float = flight.position.y
	fly(intent(0.0, 0.0, 0.0, -1.0), 0.6)
	var ended: Array[float] = [INF]
	var tick: Array[int] = [0]
	fly(
		intent(0.0, 0.0),
		4.0,
		func() -> void:
			tick[0] += 1
			if not physics.is_stalled(flight) and absf(physics.roll_rate) < 30.0:
				ended[0] = minf(ended[0], tick[0] * DT)
	)
	_add("spin: recovered after (s)", ended[0], 0.0, 2.5)
	_add("spin: height for the recovery (m)", height - flight.position.y, 0.0, 500.0)


## Level "Simulation": the slow pitching of the free aircraft (phugoid) must stay bounded, the trim wheel must work.
func _by_hand() -> void:
	start("by hand")
	var free: ControlIntent = intent(0.0, 0.0)
	free.by_hand = true
	fly(free, 30.0)
	_add("by hand: speed / cruise", flight.speed / def.cruise_speed, 0.9, 1.1)
	start("trim")
	var trimmed: ControlIntent = intent(0.0, 0.0)
	trimmed.by_hand = true
	trimmed.trim = 0.4
	fly(trimmed, 3.0)
	_add("trim: nose up (deg)", flight.pitch, 1.0, 85.0)


func _assistant() -> void:
	start("assistant")
	var turn: ControlIntent = intent(1.0, 0.0)
	turn.assist = true
	var held: Array[float] = [0.0]
	fly(turn, 8.0, func() -> void: held[0] = maxf(held[0], maxf(physics.stall_left, physics.stall_right)))
	_add("assistant: separated flow in a turn", held[0], 0.0, 0.3)
	_add("assistant: turn / sheet", flight.turn_rate / def.turn_rate_limit(flight.speed), 0.88, 1.03)
	_add("assistant: height in a turn (m)", absf(flight.position.y - START_HEIGHT), 0.0, 25.0)
	var level: ControlIntent = intent(0.0, 0.0)
	level.assist = true
	fly(level, 5.0)
	_add("assistant: bank after it (deg)", absf(flight.bank), 0.0, 3.0)


## Mass, centre of gravity and air density must act through the equations: nothing in the results is written down.
func _loads() -> void:
	start("mass")
	var turn: float = _hardest_turn()
	start("mass + 20 %")
	physics.sizing.mass *= 1.2
	physics.sizing.inertia *= 1.2
	physics.take_attitude(flight)
	_add("mass + 20 %: turn / turn before", _hardest_turn() / turn, 0.7, 0.92)
	start("balance ahead")
	# Centre of gravity 5 % of the chord further ahead and nobody trims: the nose falls.
	physics.prepare(flight, true)
	var before: float = flight.pitch
	physics.sizing.wing_ahead -= 0.05 * physics.sizing.chord
	var free: ControlIntent = intent(0.0, 0.0)
	free.by_hand = true
	fly(free, 2.0)
	_add("balance 5 % ahead: pitch change in 2 s (deg)", flight.pitch - before, -60.0, -1.0)
	start("altitude")
	_place(3000.0)
	fly(intent(0.0, 0.0), 1.0)
	var high: float = physics.attack
	start("sea level")
	fly(intent(0.0, 0.0), 1.0)
	_add("3000 m: angle of attack / at 300 m", high / physics.attack, 1.15, 1.6)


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
	_fly_steps(intent(0.0, 0.6, 1.0), 2.0, delta)
	_fly_steps(intent(0.0, 0.0, 1.0), 3.0, delta)


func _fly_steps(controls: ControlIntent, seconds: float, delta: float) -> void:
	for i: int in roundi(seconds / delta):
		flight.step(controls, delta)


func _hardest_turn() -> float:
	var best: Array[float] = [0.0]
	fly(
		intent(0.0, SegmentDynamics.BUFFET_STICK),
		1.0,
		func() -> void: best[0] = maxf(best[0], physics.path_turn(flight).length())
	)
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
	]:
		row.append("%.4f" % value)
	return row
