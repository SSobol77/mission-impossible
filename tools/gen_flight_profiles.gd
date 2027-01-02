# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Writes `content/flight/profiles/*.tres` (M8-84, docs/17-flight-physics.md §8) from the numbers of the owner's
## specification, `tests/fixtures/flight/fdm_balance_profiles_v1.json`. The specification leaves the control derivatives
## open to calibration: each aircraft flies the step responses F04 to F06, and its three derivatives are scaled until
## the peaks are the reference rates.
## Run: godot --headless --path . -s tools/gen_flight_profiles.gd [-- --check]
extends SceneTree

const SOURCE: String = "res://tests/fixtures/flight/fdm_balance_profiles_v1.json"
const FOLDER: String = "res://content/flight/profiles/"
const ROUNDS: int = 6
const TOLERANCE: float = 0.02
## Full elevator has to reach the critical angle with this reserve. Where the reference pitch rate gives less, the
## elevator becomes stronger, at most by this share (the specification allows 30 %).
const STALL_RESERVE: float = 1.45
## Radii of gyration around roll, pitch and yaw as shares of half span, half length and half the mean of both
## (statistics of built aircraft, D. P. Raymer, "Aircraft Design", table of nondimensional radii of gyration).
const GYRATION_SINGLE: Vector3 = Vector3(0.25, 0.38, 0.39)
const GYRATION_HEAVY: Vector3 = Vector3(0.34, 0.29, 0.44)
const GYRATION_JET: Vector3 = Vector3(0.23, 0.38, 0.52)
## The yaw inertia of a flat body is the sum of the other two; an aircraft with its height stays just below. The table
## gives jets more than that with the short, wide bodies of the game, which no real body can have.
const FLATNESS: float = 0.97
## Power per kilogram of piston aircraft by role (scout, fighter, bomber), W/kg, and thrust of jets as a share of their
## weight. The specification knows only the thrust at the top speed, with which no aircraft could climb over a loop or
## gain speed in less than a minute. Real fighters of the time had 300 to 380 W/kg, bombers 150 to 220.
const POWER_LOADINGS: Array[float] = [330.0, 330.0, 190.0]
const THRUST_LOADINGS: Array[float] = [0.5, 0.5, 0.28]
const WIDE_SPAN: float = 20.0
const MORE_ELEVATOR: float = 1.28
const STEEP_GEARING: float = 0.5


func _initialize() -> void:
	var is_check: bool = OS.get_cmdline_user_args().has("--check")
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
	var failures: int = 0
	var aircraft: Array = source["aircraft"]
	for entry: Dictionary in aircraft:
		var seed_data: Dictionary = entry["seed"]
		var id: String = entry["id"]
		var profile: FlightProfileDef = _from_seed(StringName(id), seed_data, roundi(_number(entry["role"])))
		var worst: float = _calibrate(profile, seed_data)
		if _stall_share(profile, seed_data) > MORE_ELEVATOR:
			# A heavy aircraft with a gentle answer around the middle: the way of the elevator grows faster behind it.
			profile.elevator_gearing = STEEP_GEARING
			worst = _calibrate(profile, seed_data)
		profile.pitch_by_elevator = snappedf(
			profile.pitch_by_elevator * clampf(_stall_share(profile, seed_data), 1.0, MORE_ELEVATOR), 0.0001
		)
		if worst > TOLERANCE:
			failures += 1
			printerr("%s: step responses miss their references by %.1f %%" % [id, worst * 100.0])
		var text: String = _text(profile)
		var path: String = FOLDER + id + ".tres"
		if is_check:
			if FileAccess.get_file_as_string(path) != text:
				failures += 1
				printerr("%s differs, run tools/gen_flight_profiles.gd" % path)
			continue
		var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		file.store_string(text)
		file.close()
	print("gen_flight_profiles: %d aircraft, %d problem(s)" % [aircraft.size(), failures])
	quit(1 if failures > 0 else 0)


func _from_seed(id: StringName, data: Dictionary, role: int) -> FlightProfileDef:
	var out: FlightProfileDef = FlightProfileDef.new()
	out.aircraft_id = id
	out.status = FlightProfileDef.Status.CALIBRATED
	out.span = data["span_m"]
	out.aspect_ratio = data["aspect_ratio_effective"]
	out.mass = data["mass_kg_effective"]
	out.lift_zero = data["cl0"]
	out.lift_slope = data["cl_alpha_per_rad"]
	out.lift_max = data["cl_max"]
	out.drag_zero = data["cd0"]
	out.drag_induced = data["induced_drag_k"]
	out.pitch_by_attack = data["cm_alpha_per_rad"]
	out.pitch_damping = data["cm_q"]
	out.yaw_by_slip = data["cn_beta"]
	out.yaw_damping = data["cn_r"]
	out.side_by_slip = data["cy_beta_per_rad"]
	out.roll_by_aileron = data["cl_delta_aileron_per_rad"]
	out.pitch_by_elevator = data["cm_delta_elevator_per_rad"]
	out.yaw_by_rudder = data["cn_delta_rudder_per_rad"]
	out.aileron_deg = data["aileron_max_deg"]
	out.elevator_up_deg = data["elevator_up_deg"]
	out.elevator_down_deg = data["elevator_down_deg"]
	out.rudder_deg = data["rudder_max_deg"]
	out.surface_rate_deg_s = data["surface_rate_deg_s"]
	var is_jet: bool = data["engine_kind"] == "jet"
	out.engine = AirframeDef.EngineKind.JET if is_jet else AirframeDef.EngineKind.PROPELLER
	out.spool_time = data["engine_lag_s"]
	# The Kestrel drops bombs, but it is a light aircraft like the scouts.
	var kind: int = 0 if role == 2 and out.span < WIDE_SPAN else role
	out.power_loading = POWER_LOADINGS[kind]
	out.thrust_loading = THRUST_LOADINGS[kind]
	out.inertia = _inertia(out, (load("res://content/aircraft/%s.tres" % id) as AircraftDef).airframe)
	return out


## Moments of inertia around roll, pitch and yaw from radii of gyration that are usual for the layout. Those of the
## specification are not used (M8-86): around the roll axis they are 1.6 to 4 times those of a real aircraft of this
## size, and larger than around the pitch axis, so the aircraft answered to the ailerons late and rolled on for long.
static func _inertia(profile: FlightProfileDef, shape: AirframeDef) -> Vector3:
	var radii: Vector3 = GYRATION_SINGLE
	if shape.span >= WIDE_SPAN or shape.propellers > 1:
		radii = GYRATION_HEAVY
	elif shape.engine == AirframeDef.EngineKind.JET:
		radii = GYRATION_JET
	# The specification gives some types another span than their model has: the length keeps the proportions.
	var length: float = shape.length * profile.span / shape.span
	var half: Vector3 = Vector3(profile.span, length, (profile.span + length) * 0.5) * 0.5
	var arms: Vector3 = radii * half
	var inertia: Vector3 = arms * arms * profile.mass
	inertia.z = minf(inertia.z, (inertia.x + inertia.y) * FLATNESS)
	return inertia.snappedf(1.0)


static func _number(value: Variant) -> float:
	return float(str(value))


## Fits the three control derivatives; returns the largest relative error that is left.
func _calibrate(profile: FlightProfileDef, data: Dictionary) -> float:
	var def: AircraftDef = (load("res://content/aircraft/%s.tres" % profile.aircraft_id) as AircraftDef).duplicate()
	def.flight_profile = profile
	var wanted: Vector3 = Vector3(
		_number(data["reference_roll_rate_deg_s"]),
		_number(data["reference_pitch_step_peak_deg_s"]),
		_number(data["reference_yaw_step_peak_deg_s"])
	)
	var worst: float = INF
	for i: int in ROUNDS:
		var rig: FlightRig = FlightRig.new(def)
		var measured: Vector3 = Vector3(
			minf(rig.step_response(0, 1.0, 1.5), rig.step_response(0, -1.0, 1.5)),
			rig.step_response(1, 0.25, 1.0),
			(rig.step_response(2, 0.25, 1.0) + rig.step_response(2, -0.25, 1.0)) * 0.5
		)
		var share: Vector3 = wanted / measured.max(Vector3.ONE * 0.1)
		worst = maxf(absf(share.x - 1.0), maxf(absf(share.y - 1.0), absf(share.z - 1.0)))
		if worst < TOLERANCE * 0.25:
			break
		profile.roll_by_aileron = snappedf(profile.roll_by_aileron * share.x, 0.0001)
		profile.pitch_by_elevator = snappedf(profile.pitch_by_elevator * share.y, 0.0001)
		profile.yaw_by_rudder = snappedf(profile.yaw_by_rudder * share.z, 0.0001)
	return worst


## Elevator that is needed to hold the critical angle with STALL_RESERVE, as a multiple of the one of the profile.
func _stall_share(profile: FlightProfileDef, data: Dictionary) -> float:
	var def: AircraftDef = load("res://content/aircraft/%s.tres" % profile.aircraft_id) as AircraftDef
	var sizing: AirframeSizing = AirframeSizing.new(def, profile.airframe(def.airframe), profile)
	var cruise_angle: float = deg_to_rad(_number(data["alpha_cruise_deg_seed"])) + sizing.incidence
	var needed: float = -profile.pitch_by_attack * (sizing.critical - cruise_angle) * STALL_RESERVE
	return needed / (profile.pitch_by_elevator * deg_to_rad(profile.elevator_up_deg))


## The resource as text, with stable order and rounding.
static func _text(profile: FlightProfileDef) -> String:
	var lines: PackedStringArray = PackedStringArray(
		[
			'[gd_resource type="Resource" script_class="FlightProfileDef" load_steps=2 format=3]',
			"",
			'[ext_resource type="Script" path="res://src/data/flight_profile_def.gd" id="1"]',
			"",
			"[resource]",
			'script = ExtResource("1")',
		]
	)
	for property: Dictionary in profile.get_property_list():
		var usage: int = property["usage"]
		if usage & PROPERTY_USAGE_SCRIPT_VARIABLE == 0 or usage & PROPERTY_USAGE_STORAGE == 0:
			continue
		var name: String = property["name"]
		var value: Variant = profile.get(name)
		lines.append("%s = %s" % [name, _literal(value)])
	return "\n".join(lines) + "\n"


static func _literal(value: Variant) -> String:
	if value is float:
		var number: float = value
		return String.num(number, 4) if number != floorf(number) else "%.1f" % number
	return var_to_str(value)
