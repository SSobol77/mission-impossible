# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Validation report of the segment flight physics (M8-83, docs/17-flight-physics.md §7).
##
##   godot --headless --path . -s tools/flight_report.gd [-- --aircraft blue_fighter_t1,...] [--csv DIR] [--all]
##
## Every aircraft flies the test flights of `FlightValidation`. Prints a line for each value out of its range (with
## `--all` every value) and exits with 1 when there is one. `--csv` writes the telemetry of every tick, one file per
## aircraft.
extends SceneTree

const DIR: String = "res://content/aircraft"


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var wanted: PackedStringArray = _option(args, "--aircraft").split(",", false)
	var csv: String = _option(args, "--csv")
	var shows_all: bool = args.has("--all")
	var failed: int = 0
	var checked: int = 0
	for file: String in ResourceLoader.list_directory(DIR):
		var id: String = file.get_basename()
		if not file.ends_with(".tres") or not (wanted.is_empty() or wanted.has(id)):
			continue
		var def: AircraftDef = load(DIR.path_join(file)) as AircraftDef
		if def == null or def.airframe == null:
			continue
		var validation: FlightValidation = FlightValidation.new(def)
		validation.records = csv != ""
		for finding: FlightValidation.Finding in validation.run():
			checked += 1
			failed += int(not finding.is_met())
			if shows_all or not finding.is_met():
				print(
					(
						"%-4s %-18s %-44s %9.3f  [%.3f, %.3f]"
						% [
							"ok" if finding.is_met() else "FAIL",
							id,
							finding.name,
							finding.value,
							finding.lowest,
							finding.highest
						]
					)
				)
		if csv != "":
			_write(csv.path_join(id + ".csv"), validation.telemetry)
	print("flight_report: %d values, %d out of range" % [checked, failed])
	quit(1 if failed > 0 or checked == 0 else 0)


static func _option(args: PackedStringArray, name: String) -> String:
	var at: int = args.find(name)
	return args[at + 1] if at >= 0 and at + 1 < args.size() else ""


static func _write(path: String, rows: Array[PackedStringArray]) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("flight_report: cannot write %s" % path)
		return
	file.store_csv_line(FlightValidation.COLUMNS)
	for row: PackedStringArray in rows:
		file.store_csv_line(row)
