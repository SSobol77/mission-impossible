# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Heights of the three altitude bands above ground level, in metres (world units).
## Baseline v0: LOW 30 m, MID 120 m, HIGH 300 m (docs/04-aircraft-units.md, GDD §3).
class_name AltitudeBandsDef
extends Resource

@export_range(1.0, 1000.0, 0.5, "suffix:m") var low_height: float = 30.0
@export_range(1.0, 1000.0, 0.5, "suffix:m") var mid_height: float = 120.0
@export_range(1.0, 1000.0, 0.5, "suffix:m") var high_height: float = 300.0
## The band changes only this far beyond the middle between two band heights, so an aircraft flying
## right on the border does not flicker between bands.
@export_range(0.0, 50.0, 0.5, "suffix:m") var border_hysteresis: float = 5.0


## Height in metres of `band`.
func height_of(band: AltitudeBand.Band) -> float:
	match band:
		AltitudeBand.Band.LOW:
			return low_height
		AltitudeBand.Band.MID:
			return mid_height
		_:
			return high_height


## Band of an aircraft at `height` that was in `current`: the borders are half-way between the band heights.
func band_at(height: float, current: AltitudeBand.Band) -> AltitudeBand.Band:
	var low_border: float = (low_height + mid_height) * 0.5
	var high_border: float = (mid_height + high_height) * 0.5
	low_border += border_hysteresis * (1.0 if current == AltitudeBand.Band.LOW else -1.0)
	high_border += border_hysteresis * (-1.0 if current == AltitudeBand.Band.HIGH else 1.0)
	if height < low_border:
		return AltitudeBand.Band.LOW
	return AltitudeBand.Band.MID if height < high_border else AltitudeBand.Band.HIGH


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
	var narrowest: float = minf(mid_height - low_height, high_height - mid_height)
	if border_hysteresis < 0.0 or (narrowest > 0.0 and border_hysteresis >= narrowest * 0.5):
		errors.append("border_hysteresis (%s) must be >= 0 and below half a band step" % border_hysteresis)
	return errors
