# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Test flights to the service ceiling (M8-100, docs/17-flight-physics.md §3.1).
##
##   godot --headless --path . -s tools/climb_report.gd [-- --aircraft blue_fighter_t1,...] [--from 500]
##     [--trace] [--pilots gentle,steep]
##
## Every aircraft climbs by hand with full power, flown by each `ClimbTest.Pilot`: short pulls, one long pull, pulls all
## the way, and a pull with a touch of the ailerons. The report shows whether it arrives, how long it takes, how smooth
## the climb was, and what happens in the last 100 m.
extends SceneTree

const DIR: String = "res://content/aircraft"


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var wanted: PackedStringArray = _option(args, "--aircraft").split(",", false)
	var pilots: PackedStringArray = _option(args, "--pilots").split(",", false)
	var start: float = _option(args, "--from").to_float() if args.has("--from") else 500.0
	var failed: int = 0
	print(ClimbTest.HEADER)
	for file: String in ResourceLoader.list_directory(DIR):
		var id: String = file.get_basename()
		if not file.ends_with(".tres") or not (wanted.is_empty() or wanted.has(id)):
			continue
		var def: AircraftDef = load(DIR.path_join(file)) as AircraftDef
		if def == null or def.airframe == null:
			continue
		for pilot: ClimbTest.Pilot in ClimbTest.Pilot.values():
			var name: String = ClimbTest.Pilot.keys()[pilot]
			if not (pilots.is_empty() or pilots.has(name.to_lower())):
				continue
			var test: ClimbTest = ClimbTest.new(def, pilot)
			test.traces = args.has("--trace")
			test.run(start)
			print("%-20s %s" % [id, test.line()])
			for error: String in test.errors():
				failed += 1
				print("  FAIL " + error)
	print("climb_report: %d faults" % failed)
	quit(1 if failed > 0 else 0)


static func _option(args: PackedStringArray, name: String) -> String:
	var at: int = args.find(name)
	return args[at + 1] if at >= 0 and at + 1 < args.size() else ""
