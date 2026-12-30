# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Shape and engine of one aircraft type for the segment flight physics (`SegmentDynamics`, M8-83,
## docs/17-flight-physics.md). Lives in `content/airframes/*.tres`.
##
## It holds what can be measured on the airframe. Mass, drag, stability and control travel come from the
## `FlightProfileDef` of the aircraft, the engine power is solved from the top speed in `AircraftDef`.
## Units: metres, square metres, degrees, seconds; shares are fractions of 1.
class_name AirframeDef
extends Resource

enum EngineKind { PROPELLER = 0, JET = 1 }

@export_group("Wing")
@export_range(3.0, 60.0, 0.1, "suffix:m") var span: float = 10.0
@export_range(4.0, 400.0, 0.1, "suffix:m²") var wing_area: float = 15.0
## Largest lift coefficient of the clean wing.
@export_range(0.8, 2.5, 0.01) var lift_max: float = 1.4
## Angle (deg) over which the flow separates after the critical angle: small = the wing drops suddenly.
@export_range(3.0, 30.0, 0.1, "suffix:deg") var stall_width_deg: float = 17.0
## Smaller angle of the wing tips: the root stalls first and the ailerons work longer.
@export_range(0.0, 6.0, 0.1, "suffix:deg") var washout_deg: float = 1.5
@export_range(-5.0, 10.0, 0.1, "suffix:deg") var dihedral_deg: float = 4.0

@export_group("Body and tail")
@export_range(3.0, 60.0, 0.1, "suffix:m") var length: float = 8.0
## Distance from the centre of gravity to the tail surfaces.
@export_range(1.5, 30.0, 0.1, "suffix:m") var tail_arm: float = 4.8

## Eye of the camera view PILOT (M8-90): just above the cockpit, in the space of the model (forward = -Z).
@export var pilot_view: Vector3 = Vector3(0.0, 1.6, 0.0)

@export_group("Controls")
## Travel of the control surfaces and the fastest they move.
@export_range(10.0, 45.0, 0.5, "suffix:deg") var elevator_up_deg: float = 28.0
@export_range(5.0, 45.0, 0.5, "suffix:deg") var elevator_down_deg: float = 20.0
@export_range(5.0, 45.0, 0.5, "suffix:deg") var aileron_deg: float = 20.0
@export_range(5.0, 45.0, 0.5, "suffix:deg") var rudder_deg: float = 25.0
@export_range(20.0, 400.0, 5.0, "suffix:deg/s") var control_rate_deg_s: float = 140.0

@export_group("Engine")
@export var engine: EngineKind = EngineKind.PROPELLER
## Number of propellers; several ones turn against each other in pairs and feather when the engines are switched off.
@export_range(1, 8) var propellers: int = 1
@export_range(0.0, 10.0, 0.05, "suffix:m") var propeller_radius: float = 1.4
## Revolutions per minute at full power.
@export_range(0.0, 6000.0, 10.0) var propeller_rpm: float = 2400.0
## +1 = clockwise seen by the pilot, -1 = the other way, 0 = propellers that balance each other.
@export_range(-1, 1) var propeller_turn: int = 1
## Share of the tail that stands in the slipstream.
@export_range(0.0, 1.0, 0.05) var slipstream_share: float = 0.6
## Time constant with which the power follows the lever.
@export_range(0.05, 8.0, 0.05, "suffix:s") var spool_time: float = 0.5


func mean_chord() -> float:
	return wing_area / span


func aspect_ratio() -> float:
	return span * span / wing_area


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if not (span > 0.0 and wing_area > 0.0 and length > 0.0):
		errors.append("span, wing_area and length must be > 0")
	elif aspect_ratio() < 1.5 or aspect_ratio() > 20.0:
		errors.append("aspect ratio must be within [1.5, 20] (got %s)" % aspect_ratio())
	if not (lift_max >= 0.8 and lift_max <= 2.5):
		errors.append("lift_max must be within [0.8, 2.5] (got %s)" % lift_max)
	if not (stall_width_deg >= 3.0):
		errors.append("stall_width_deg must be >= 3 (got %s)" % stall_width_deg)
	if not (tail_arm > 0.0):
		errors.append("tail_arm must be > 0 (got %s)" % tail_arm)
	for travel: float in [elevator_up_deg, elevator_down_deg, aileron_deg, rudder_deg, control_rate_deg_s]:
		if not (travel > 0.0):
			errors.append("travel and rate of the control surfaces must be > 0")
	if pilot_view.x != 0.0 or pilot_view.y <= 0.0 or absf(pilot_view.z) > length:
		errors.append("pilot_view must be above the middle line of the airframe (got %s)" % pilot_view)
	if propellers < 1:
		errors.append("propellers must be >= 1 (got %s)" % propellers)
	if engine == EngineKind.PROPELLER and not (propeller_radius > 0.0 and propeller_rpm > 0.0):
		errors.append("a propeller needs a radius and revolutions")
	if not (spool_time > 0.0):
		errors.append("spool_time must be > 0 (got %s)" % spool_time)
	return errors
