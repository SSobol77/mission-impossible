# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Shape and engine of one aircraft type for the segment flight physics (`SegmentDynamics`, M8-83,
## docs/17-flight-physics.md). Lives in `content/airframes/*.tres`.
##
## It holds what can be measured on the airframe. Mass, drag, engine power and control travel are not typed in: they are
## solved from the performance sheet in `AircraftDef` (speeds, acceleration, turn and roll rate), so an upgrade of the
## engine or a balance change cannot disagree with the physics.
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
@export_range(3.0, 20.0, 0.1, "suffix:deg") var stall_width_deg: float = 9.0
## Smaller angle of the wing tips: the root stalls first and the ailerons work longer.
@export_range(0.0, 6.0, 0.1, "suffix:deg") var washout_deg: float = 1.5
@export_range(-5.0, 10.0, 0.1, "suffix:deg") var dihedral_deg: float = 4.0
## Span efficiency (Oswald): losses of the induced drag.
@export_range(0.4, 1.0, 0.01) var span_efficiency: float = 0.8

@export_group("Body and tail")
@export_range(3.0, 60.0, 0.1, "suffix:m") var length: float = 8.0
## Distance from the centre of gravity to the tail surfaces.
@export_range(1.5, 30.0, 0.1, "suffix:m") var tail_arm: float = 4.8
@export_range(0.05, 0.5, 0.01) var tailplane_share: float = 0.2
@export_range(0.03, 0.4, 0.01) var fin_share: float = 0.1
## Distance from the centre of gravity to the neutral point in mean chords: small = nervous, large = steady.
@export_range(0.02, 0.4, 0.01) var static_margin: float = 0.12

@export_group("Controls")
## Travel of the control surfaces and the fastest they move.
@export_range(10.0, 45.0, 0.5, "suffix:deg") var elevator_up_deg: float = 28.0
@export_range(5.0, 45.0, 0.5, "suffix:deg") var elevator_down_deg: float = 20.0
@export_range(5.0, 45.0, 0.5, "suffix:deg") var aileron_deg: float = 20.0
@export_range(5.0, 45.0, 0.5, "suffix:deg") var rudder_deg: float = 25.0
@export_range(20.0, 400.0, 5.0, "suffix:deg/s") var control_rate_deg_s: float = 140.0
## Speed up to which the pilot can hold full travel against the air (hinge moments), as a share of the cruising speed.
@export_range(0.6, 2.0, 0.05) var hand_speed_share: float = 1.0

@export_group("Engine")
@export var engine: EngineKind = EngineKind.PROPELLER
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
	if not (span_efficiency >= 0.4 and span_efficiency <= 1.0):
		errors.append("span_efficiency must be within [0.4, 1] (got %s)" % span_efficiency)
	if not (tail_arm > 0.0 and tailplane_share > 0.0 and fin_share > 0.0):
		errors.append("tail_arm, tailplane_share and fin_share must be > 0")
	if not (static_margin >= 0.02):
		errors.append("static_margin must be >= 0.02: the aircraft would be unstable (got %s)" % static_margin)
	for travel: float in [elevator_up_deg, elevator_down_deg, aileron_deg, rudder_deg, control_rate_deg_s]:
		if not (travel > 0.0):
			errors.append("travel and rate of the control surfaces must be > 0")
	if not (hand_speed_share > 0.0):
		errors.append("hand_speed_share must be > 0 (got %s)" % hand_speed_share)
	if engine == EngineKind.PROPELLER and not (propeller_radius > 0.0 and propeller_rpm > 0.0):
		errors.append("a propeller needs a radius and revolutions")
	if not (spool_time > 0.0):
		errors.append("spool_time must be > 0 (got %s)" % spool_time)
	return errors
