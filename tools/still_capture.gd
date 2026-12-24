# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Still frames for store screenshots (M8-05): saves the viewport as PNG at given elapsed times.
## Env: CAPTURE_STILLS (comma list of seconds, e.g. "6,12.5"), CAPTURE_STILL_DIR (output folder),
## CAPTURE_STILL_PREFIX (file name prefix, default "still"). Files: <prefix>_<index>.png.
## With CAPTURE_STILLS set, `done()` turns true after the last still so the capture can quit early.
class_name StillCapture
extends RefCounted

var times: PackedFloat64Array = PackedFloat64Array()
var directory: String = ""
var prefix: String = "still"
var saved: int = 0


static func from_env() -> StillCapture:
	var capture: StillCapture = StillCapture.new()
	for part: String in OS.get_environment("CAPTURE_STILLS").split(",", false):
		if part.strip_edges().is_valid_float():
			capture.times.append(part.strip_edges().to_float())
	capture.times.sort()
	capture.directory = OS.get_environment("CAPTURE_STILL_DIR")
	if OS.has_environment("CAPTURE_STILL_PREFIX"):
		capture.prefix = OS.get_environment("CAPTURE_STILL_PREFIX")
	if capture.directory == "":
		capture.directory = "user://stills"
	return capture


func enabled() -> bool:
	return not times.is_empty()


func done() -> bool:
	return enabled() and saved >= times.size()


## Call once per rendered frame with the elapsed time; saves every still that has become due.
func update(elapsed: float, viewport: Viewport) -> void:
	while saved < times.size() and elapsed >= times[saved]:
		DirAccess.make_dir_recursive_absolute(directory)
		var path: String = directory.path_join("%s_%d.png" % [prefix, saved + 1])
		var err: Error = viewport.get_texture().get_image().save_png(path)
		print("still: %s %s %s" % [path, viewport.get_visible_rect().size, error_string(err)])
		saved += 1
