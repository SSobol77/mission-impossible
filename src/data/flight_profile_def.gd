# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Real scale data of one crewed aircraft for the level "Simulation" (M8-84, docs/17-flight-physics.md §8): masses and
## coefficients of the owner's specification "FDM 6DoF". Lives in `content/flight/profiles/<aircraft id>.tres`, one
## file per id. Speeds stay in `AircraftDef`: `min_speed` is the stall in level flight, thrust follows from the drag at
## `max_speed`. The aircraft are fictional; nothing here describes a real one.
## Signs: positive roll, pitch and yaw = right wing down, nose up, nose right. SI units, derivatives per rad.
class_name FlightProfileDef
extends Resource

## Proposed = numbers of the specification; calibrated = the control derivatives were fitted in simulation; qualified =
## every case of `tools/flight_qualify.py` passed and the owner accepted it.
enum Status { PROPOSED = 0, CALIBRATED = 1, QUALIFIED = 2 }

@export var aircraft_id: StringName = &""
@export var status: Status = Status.PROPOSED

@export_group("Body")
@export_range(3.0, 60.0, 0.1, "suffix:m") var span: float = 10.0
@export_range(2.0, 15.0, 0.05) var aspect_ratio: float = 6.0
@export_range(100.0, 100000.0, 0.01, "suffix:kg") var mass: float = 2500.0
## Moments of inertia around the roll, the pitch and the yaw axis, kg m².
@export var inertia: Vector3 = Vector3(14000.0, 5400.0, 18800.0)

@export_group("Wing")
@export var lift_zero: float = 0.1
@export var lift_slope: float = 4.9
@export var lift_max: float = 1.46
@export var drag_zero: float = 0.036
@export var drag_induced: float = 0.08

@export_group("Stability")
@export var pitch_by_attack: float = -0.72
@export var pitch_damping: float = -8.0
@export var yaw_by_slip: float = 0.1
@export var yaw_damping: float = -0.2
@export var side_by_slip: float = -0.65

@export_group("Controls")
## Roll moment of the ailerons, pitch moment of the elevator, yaw moment of the rudder.
@export var roll_by_aileron: float = 0.2
@export var pitch_by_elevator: float = 0.85
@export var yaw_by_rudder: float = 0.16
@export_range(5.0, 45.0, 0.5, "suffix:deg") var aileron_deg: float = 22.0
@export_range(5.0, 45.0, 0.5, "suffix:deg") var elevator_up_deg: float = 25.0
@export_range(5.0, 45.0, 0.5, "suffix:deg") var elevator_down_deg: float = 20.0
## Gearing between stick and elevator: 0 = proportional, 0.5 = half as fast in the middle, full travel at the stop. It
## lets the same elevator be gentle in cruising flight and still strong enough to stall the wing.
@export_range(0.0, 0.8, 0.05) var elevator_gearing: float = 0.4
@export_range(5.0, 45.0, 0.5, "suffix:deg") var rudder_deg: float = 25.0
@export_range(10.0, 400.0, 1.0, "suffix:deg/s") var surface_rate_deg_s: float = 110.0

@export_group("Engine")
@export var engine: AirframeDef.EngineKind = AirframeDef.EngineKind.PROPELLER
@export_range(0.05, 8.0, 0.05, "suffix:s") var spool_time: float = 0.4
## Power of all piston engines for every kilogram of aircraft: it decides acceleration, climb and whether a loop
## succeeds. The top speed stays that of the sheet, because there the blades reach their coarsest angle (`PowerPlant`).
@export_range(20.0, 600.0, 1.0, "suffix:W/kg") var power_loading: float = 250.0
## Thrust of a turbine at take-off as a share of the weight of the aircraft.
@export_range(0.05, 1.5, 0.01) var thrust_loading: float = 0.4


func wing_area() -> float:
	return span * span / aspect_ratio


func mean_chord() -> float:
	return span / aspect_ratio


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if aircraft_id == &"":
		errors.append("aircraft_id must be set")
	for value: float in [
		span,
		aspect_ratio,
		mass,
		inertia.x,
		inertia.y,
		inertia.z,
		spool_time,
		surface_rate_deg_s,
		power_loading,
		thrust_loading
	]:
		if not (is_finite(value) and value > 0.0):
			errors.append("body, engine lag and surface rate must be finite and > 0 (got %s)" % value)
	if not (
		inertia.x + inertia.y >= inertia.z and inertia.y + inertia.z >= inertia.x and inertia.z + inertia.x >= inertia.y
	):
		errors.append("inertia %s breaks the triangle inequality: no body has it" % inertia)
	if not (lift_slope > 0.0 and lift_max > lift_zero and lift_zero >= 0.0):
		errors.append("the lift curve must rise from lift_zero >= 0 to lift_max")
	if not (drag_zero > 0.0 and drag_induced > 0.0):
		errors.append("drag_zero and drag_induced must be > 0")
	for value: float in [pitch_by_attack, pitch_damping, yaw_damping, side_by_slip]:
		if not (is_finite(value) and value < 0.0):
			errors.append("a stable aircraft needs negative pitch and side derivatives (got %s)" % value)
	for value: float in [yaw_by_slip, roll_by_aileron, pitch_by_elevator, yaw_by_rudder]:
		if not (is_finite(value) and value > 0.0):
			errors.append("yaw_by_slip and the control derivatives must be > 0 (got %s)" % value)
	if not (elevator_gearing >= 0.0 and elevator_gearing <= 0.8):
		errors.append("elevator_gearing must be within [0, 0.8] (got %s)" % elevator_gearing)
	for value: float in [aileron_deg, elevator_up_deg, elevator_down_deg, rudder_deg]:
		if not (value >= 5.0 and value <= 45.0):
			errors.append("travel of a control surface must be within [5, 45] deg (got %s)" % value)
	return errors


## The airframe `shape` with the measures of this profile; what the profile does not know stays.
func airframe(shape: AirframeDef) -> AirframeDef:
	var out: AirframeDef = shape.duplicate() as AirframeDef
	out.span = span
	out.wing_area = wing_area()
	out.lift_max = lift_max
	out.elevator_up_deg = elevator_up_deg
	out.elevator_down_deg = elevator_down_deg
	out.aileron_deg = aileron_deg
	out.rudder_deg = rudder_deg
	out.control_rate_deg_s = surface_rate_deg_s
	out.engine = engine
	out.spool_time = spool_time
	return out
