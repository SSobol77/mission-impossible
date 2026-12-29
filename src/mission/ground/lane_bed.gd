# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## How vehicles stand along one lane (M8-65): height of the ground and its slope every few metres, read once from the
## `GroundSurface` at load time. During the mission a pose is an interpolation between two stations.
class_name LaneBed
extends RefCounted

const STATION_M: float = 3.0
## Half track width and half length of a vehicle (m).
const HALF: Vector2 = Vector2(1.5, 2.8)

var _step: float = STATION_M
var _heights: PackedFloat32Array = PackedFloat32Array()
var _ups: PackedVector3Array = PackedVector3Array()


## Null when the map has no ground to stand on (tests, bare scenes).
static func along(points: PackedVector3Array, surface: GroundSurface) -> LaneBed:
	if surface == null or not surface.has_ground() or points.size() < 2:
		return null
	var starts: PackedFloat32Array = PackedFloat32Array([0.0])
	for i: int in range(1, points.size()):
		starts.append(starts[i - 1] + points[i - 1].distance_to(points[i]))
	var length: float = starts[starts.size() - 1]
	var bed: LaneBed = LaneBed.new()
	var steps: int = maxi(1, ceili(length / STATION_M))
	bed._step = length / steps
	var segment: int = 0
	for i: int in steps + 1:
		var distance: float = minf(i * bed._step, length)
		while segment < points.size() - 2 and starts[segment + 1] < distance:
			segment += 1
		var from: Vector3 = points[segment]
		var to: Vector3 = points[segment + 1]
		var span: float = starts[segment + 1] - starts[segment]
		var at: Vector3 = from.lerp(to, clampf((distance - starts[segment]) / span, 0.0, 1.0) if span > 0.0 else 0.0)
		var pose: Transform3D = surface.pose(at, to - from, HALF)
		bed._heights.append(pose.origin.y)
		bed._ups.append(pose.basis.y)
	return bed


## The pose `at`, `distance` metres along the lane, facing `forward`; both directions of travel are fine.
func pose(at: Vector3, distance: float, forward: Vector3) -> Transform3D:
	var place: float = clampf(distance / _step, 0.0, _heights.size() - 1)
	var i: int = mini(int(place), _heights.size() - 2)
	var up: Vector3 = _ups[i].lerp(_ups[i + 1], place - i).normalized()
	var side: Vector3 = forward.cross(up).normalized()
	var height: float = lerpf(_heights[i], _heights[i + 1], place - i)
	return Transform3D(Basis(side, up, -up.cross(side)), Vector3(at.x, height, at.z))
