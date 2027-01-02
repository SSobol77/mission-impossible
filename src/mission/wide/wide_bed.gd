# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## How vehicles stand along a road of the generated land (M8-96). Such a road is kilometres long, so its stations are
## worked out when the first vehicle comes there, a few in a second, and not all at once when a camp wakes up.
class_name WideBed
extends LaneBed

var _surface: GroundSurface
var _points: PackedVector3Array
var _starts: PackedFloat32Array = PackedFloat32Array([0.0])


static func on_road(points: PackedVector3Array, surface: GroundSurface) -> WideBed:
	var bed: WideBed = WideBed.new()
	bed._surface = surface
	bed._points = points
	for i: int in range(1, points.size()):
		bed._starts.append(bed._starts[i - 1] + points[i - 1].distance_to(points[i]))
	var length: float = bed._starts[-1]
	var steps: int = maxi(1, ceili(length / STATION_M))
	bed._step = length / steps
	bed._heights.resize(steps + 1)
	bed._heights.fill(NAN)
	bed._ups.resize(steps + 1)
	return bed


func pose(at: Vector3, distance: float, forward: Vector3) -> Transform3D:
	var i: int = mini(int(clampf(distance / _step, 0.0, _heights.size() - 1)), _heights.size() - 2)
	_measure(i)
	_measure(i + 1)
	return super(at, distance, forward)


func _measure(station: int) -> void:
	if not is_nan(_heights[station]):
		return
	var distance: float = minf(station * _step, _starts[-1])
	var i: int = clampi(_starts.bsearch(distance) - 1, 0, _points.size() - 2)
	var span: float = _starts[i + 1] - _starts[i]
	var share: float = clampf((distance - _starts[i]) / span, 0.0, 1.0) if span > 0.0 else 0.0
	var there: Transform3D = _surface.pose(_points[i].lerp(_points[i + 1], share), _points[i + 1] - _points[i], HALF)
	_heights[station] = there.origin.y
	_ups[station] = there.basis.y
