# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Flies qualification cases (`FlightCases`, docs/17-flight-physics.md §9) and writes one JSON line per case.
## Started by `tools/flight_qualify.py`, which spreads the aircraft over processes and writes the reports.
## Run: godot --headless --path . -s tools/flight_qualify.gd -- --ids a,b [--case F07] --out FILE [--substeps 2]
##      [--telemetry DIR]
extends SceneTree


func _initialize() -> void:
	var options: Dictionary[String, String] = {}
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	for i: int in range(0, arguments.size() - 1, 2):
		options[arguments[i].trim_prefix("--")] = arguments[i + 1]
	var file: FileAccess = FileAccess.open(_option(options, "out", ""), FileAccess.WRITE)
	if file == null:
		printerr("flight_qualify: --out FILE is missing or cannot be written")
		quit(3)
		return
	var wanted: String = _option(options, "case", "")
	for id: String in _option(options, "ids", "").split(",", false):
		var entry: Dictionary = FlightCases.all_entries().get(id, {})
		var def: AircraftDef = FlightCases.definition(id)
		var tests: Array = entry.get("required_test_ids", [])
		for test: String in tests:
			var case_name: String = test.get_slice(":", 1)
			if not wanted.is_empty() and not case_name.begins_with(wanted):
				continue
			file.store_line(JSON.stringify(_run(id, case_name, def, entry, options)))
			file.flush()
	file.close()
	quit(0)


static func _option(options: Dictionary[String, String], key: String, fallback: String) -> String:
	return options[key] if options.has(key) else fallback


func _run(
	id: String, case_name: String, def: AircraftDef, entry: Dictionary, options: Dictionary[String, String]
) -> Dictionary:
	var out: Dictionary = {"id": "%s:%s" % [id, case_name], "aircraft": id, "case": case_name, "checks": []}
	if def == null or not def.is_drone and def.flight_profile == null:
		out["result"] = "BLOCKED"
		out["reason"] = "no definition or no flight profile"
		return out
	var cases: FlightCases = FlightCases.new(def, entry)
	cases.substeps = int(_option(options, "substeps", str(SegmentDynamics.SUBSTEPS)))
	cases.full_speed_seconds = float(_option(options, "full-speed-seconds", "180"))
	cases.records = options.has("telemetry")
	if not cases.run(case_name):
		out["result"] = "BLOCKED"
		out["reason"] = "the runner has no such case"
		return out
	var missed: PackedStringArray = PackedStringArray()
	var checks: Array[Dictionary] = []
	for check: FlightCases.Check in cases.checks:
		checks.append(check.as_dictionary())
		if not check.is_met():
			missed.append("%s = %.4f, wanted %.4f .. %.4f" % [check.name, check.value, check.lowest, check.highest])
	out["checks"] = checks
	out["result"] = "UNDECIDED" if checks.is_empty() else ("PASS" if missed.is_empty() else "FAIL")
	out["reason"] = "; ".join(missed)
	if cases.records and not cases.telemetry.is_empty():
		out["telemetry"] = _write_telemetry(options["telemetry"], "%s_%s.csv" % [id, case_name], cases.telemetry)
	return out


func _write_telemetry(folder: String, name: String, rows: Array[PackedStringArray]) -> String:
	var file: FileAccess = FileAccess.open(folder.path_join(name), FileAccess.WRITE)
	file.store_csv_line(FlightRig.COLUMNS)
	for row: PackedStringArray in rows:
		file.store_csv_line(row)
	file.close()
	return name
