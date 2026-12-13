# SPDX-License-Identifier: GPL-2.0-only
## Heights of the three altitude bands above ground level, in metres (world units).
## Baseline v0: LOW 30 m, MID 120 m, HIGH 300 m (docs/04-aircraft-units.md, GDD §3).
class_name AltitudeBandsDef
extends Resource

@export_range(1.0, 1000.0, 0.5, "suffix:m") var low_height: float = 30.0
@export_range(1.0, 1000.0, 0.5, "suffix:m") var mid_height: float = 120.0
@export_range(1.0, 1000.0, 0.5, "suffix:m") var high_height: float = 300.0


## Height in metres of `band`.
func height_of(band: AltitudeBand.Band) -> float:
	match band:
		AltitudeBand.Band.LOW:
			return low_height
		AltitudeBand.Band.MID:
			return mid_height
		_:
			return high_height


## Returns human-readable errors; empty means the resource is consistent.
## Invariant: 0 < low < mid < high.
func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if low_height <= 0.0:
		errors.append("low_height must be > 0 (got %s)" % low_height)
	if mid_height <= low_height:
		errors.append("mid_height (%s) must be > low_height (%s)" % [mid_height, low_height])
	if high_height <= mid_height:
		errors.append("high_height (%s) must be > mid_height (%s)" % [high_height, mid_height])
	return errors
