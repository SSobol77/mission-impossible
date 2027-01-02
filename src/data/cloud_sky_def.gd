# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Clouds and air of the slim version (M8-99, docs/19-clouds-and-light.md). Presentation only: nothing here changes what
## an aircraft, a radar or a pilot of the computer does.
class_name CloudSkyDef
extends Resource

@export_group("Lower layer")
## Flat undersides of the clouds and the highest tops, metres. Pilots climb far above them (`HighAir.top`).
@export_range(200.0, 5000.0, 10.0) var base: float = 700.0
@export_range(300.0, 8000.0, 10.0) var top: float = 1700.0
## Width after which the map of the clouds repeats, metres.
@export_range(5000.0, 60000.0, 100.0) var weather_width: float = 20000.0
## Share of the sky with clouds, by weather in the order of `WeatherDef.PRESET_NAMES`.
@export var coverage: PackedFloat32Array = [0.55, 0.85, 0.92, 0.97, 0.6, 0.45]
## Wind up there besides that of the mission, m/s: east, south.
@export var wind: Vector2 = Vector2(7.0, 3.0)
## Part of all light that a thick cloud keeps from the ground.
@export_range(0.0, 0.9, 0.01) var shadow: float = 0.42

@export_group("Upper layer")
@export var upper_coverage: PackedFloat32Array = [0.38, 0.75, 0.9, 1.0, 0.5, 0.25]
@export_range(3000.0, 12000.0, 10.0) var upper_height: float = 5200.0

@export_group("Air")
## Clear air: the colours of the map are drawn this far towards them.
@export var top_color: Color = Color(0.075, 0.23, 0.55)
@export var haze_color: Color = Color(0.56, 0.72, 0.90)
@export_range(0.0, 1.0, 0.01) var air_share: float = 0.7
## Distance at which a cloud has lost two thirds of its contrast.
@export_range(3000.0, 40000.0, 100.0) var haze_m: float = 15000.0


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if top <= base:
		errors.append("CloudSkyDef: top must be above base")
	if upper_height <= top:
		errors.append("CloudSkyDef: upper_height must be above top")
	for list: PackedFloat32Array in [coverage, upper_coverage]:
		if list.size() != WeatherDef.PRESET_NAMES.size():
			errors.append("CloudSkyDef: one coverage per weather preset is needed")
		for share: float in list:
			if share < 0.0 or share > 1.0:
				errors.append("CloudSkyDef: coverage must be in [0, 1]")
	return errors


## Clouds of a weather (lower, upper); one that has no preset counts as clear.
func coverage_of(weather: StringName) -> Vector2:
	var kind: int = maxi(WeatherDef.PRESET_NAMES.find(String(weather)), 0)
	return Vector2(coverage[kind], upper_coverage[kind])
