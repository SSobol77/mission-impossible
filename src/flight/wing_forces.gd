# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Forces of the two wing halves of `SegmentDynamics`, three segments each (docs/17-flight-physics.md §3): every
## segment has the flow of its own place. `begin()` once for a flow, then `add()` for each half; the sums are theirs.
class_name WingForces
extends RefCounted

## Flow that has separated from a wing half stays away until the angle is this much smaller (share of the critical one).
const HYSTERESIS: float = 0.18
const SEPARATION_LAG_S: float = 0.12

## Sums: lift (N, up in the body), force ahead (N), rolling and yawing moment (N m).
var up: float = 0.0
var ahead: float = 0.0
var roll: float = 0.0
var yaw: float = 0.0

var _sizing: AirframeSizing
var _shape: AirframeDef
var _turning: float = 0.0
var _rolling: float = 0.0
var _aileron: float = 0.0
var _inner: float = 1.0
var _near_ground: float = 1.0


func _init(sizing: AirframeSizing, shape: AirframeDef) -> void:
	_sizing = sizing
	_shape = shape


## `turning`, `rolling` = rates around the axes up and back of the body (rad/s), `aileron` = share, `inner` = lift
## of the
## segments in the slipstream as a multiple, `near_ground` = share of the induced drag that is left.
func begin(turning: float, rolling: float, aileron: float, inner: float, near_ground: float) -> void:
	up = 0.0
	ahead = 0.0
	roll = 0.0
	yaw = 0.0
	_turning = turning
	_rolling = rolling
	_aileron = aileron
	_inner = inner
	_near_ground = near_ground


## Adds the forces of the wing on `side` (-1 left, +1 right) and returns the share of its flow that has separated.
func add(side: float, flow: Vector3, pressure: float, separated: float, h: float) -> float:
	var reach: float = _shape.span * 0.5 * side
	var half_area: float = _sizing.area * 0.5
	var forward: float = -flow.z
	var bent: float = _sizing.incidence + deg_to_rad(_shape.dihedral_deg) * side * flow.x / maxf(absf(forward), 5.0)
	var washout: float = deg_to_rad(_shape.washout_deg)
	var shift: float = _sizing.critical * HYSTERESIS * separated
	var began: float = _sizing.begin - shift
	var ended: float = _sizing.end - shift
	var induced: float = _sizing.induced * _near_ground
	var sum: float = 0.0
	for i: int in AirframeSizing.STATIONS.size():
		var width: float = AirframeSizing.WIDTHS[i]
		var y: float = AirframeSizing.STATIONS[i] * reach
		# Velocity of this segment: that of the body plus rates x r.
		var u: float = forward + _turning * y
		var w: float = flow.y + _rolling * y
		var angle: float = atan2(-w, u) + bent - washout * (AirframeSizing.STATIONS[i] - AirframeSizing.MEAN_STATION)
		if i >= AirframeSizing.FIRST_AILERON:
			angle -= _aileron * _sizing.aileron * side
		angle = wrapf(angle, -PI, PI)
		var loose: float = smoothstep(began, ended, absf(angle))
		sum += width * loose
		var lift: float = lerpf(
			_sizing.slope * clampf(angle, -0.6, 0.6), AirframeSizing.PLATE_LIFT * sin(2.0 * angle), loose
		)
		var drag: float = lerpf(induced * lift * lift, AirframeSizing.PLATE_DRAG * sin(angle) * sin(angle), loose)
		var fast: float = sqrt(u * u + w * w)
		var share: float = pressure * half_area * width * fast
		if i < AirframeSizing.FIRST_AILERON:
			lift *= _inner
		var rise: float = share * (lift * u - drag * w)
		var forth: float = share * (-lift * w - drag * u)
		up += rise
		ahead += forth
		roll += rise * y
		yaw += forth * y
	return lerpf(separated, sum, 1.0 - exp(-h / SEPARATION_LAG_S))
