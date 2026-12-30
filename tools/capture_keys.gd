# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## A mission flown by real key events from its own start state (M8-87): what a person at the keyboard gets, nothing is
## set from outside. Prints speed, height, energy, attitude, engine and power of the flight four times a second.
##   KEYS="0+Equal 12+Up 30-Up" KEYS_SECONDS=40 xvfb-run -a godot --rendering-driver opengl3 --resolution 1280x720 \
##     --write-movie /tmp/loop.avi --fixed-fps 30 --path . res://tools/capture_keys.tscn -- --slim
## KEYS: "<second>+<key>" presses, "<second>-<key>" releases a key by its name in Godot ("Kp_4").
## "Up@75" waits after its second until the aircraft flies 75 m/s. KEYS_MISSION = id of the mission (m00),
## KEYS_AIRCRAFT = id (that of the mission), KEYS_VIEW = behind, above or pilot.
## KEYS_START="x,z,heading" or "x,z,heading,height" begins elsewhere, to film a place far from the map (M8-96) or in
## the clouds (M8-99); high up the aircraft begins with the speed that thin air needs (M8-100).
## KEYS_SCENE = flight (test flight) or dogfight (KEYS_MAP = id of its map, KEYS_FIGHTERS) instead of a mission (M8-98).
extends Node

const SCENES: Dictionary[String, String] = {
	"mission": "res://src/mission/mission_sandbox.tscn",
	"flight": "res://src/mission/test_flight.tscn",
	"dogfight": "res://src/mission/dogfight_sandbox.tscn",
}
const START_S: float = 0.5
const LOG_S: float = 0.25

var _sandbox: FlightSandbox
var _time: float = -START_S
var _logged: float = -INF
var _events: Array[PackedStringArray] = []
var _seconds: float = 30.0


func _ready() -> void:
	Settings.set_value(&"controls", &"flight_view", StringName(_environment("KEYS_VIEW", "behind")))
	var mission: String = _environment("KEYS_MISSION", "m00")
	var params: Dictionary = {MissionController.PARAMS_KEY: "res://content/missions/%s/mission.tres" % mission}
	var aircraft: String = _environment("KEYS_AIRCRAFT", "")
	if aircraft != "":
		params[MissionController.AIRCRAFT_KEY] = "res://content/aircraft/%s.tres" % aircraft
	params[DogfightDirector.PARAMS_KEY] = {
		"map": _environment("KEYS_MAP", ""), "fighters": _environment("KEYS_FIGHTERS", "3").to_int()
	}
	SceneRouter.current_params = params
	_seconds = _environment("KEYS_SECONDS", "30").to_float()
	for word: String in _environment("KEYS", "").split(" ", false):
		var press: bool = word.contains("+")
		var parts: PackedStringArray = word.split("+" if press else "-")
		var key: PackedStringArray = parts[1].split("@")
		_events.append(PackedStringArray([parts[0], "+" if press else "-", key[0], key[1] if key.size() > 1 else "0"]))
	_sandbox = (load(SCENES[_environment("KEYS_SCENE", "mission")]) as PackedScene).instantiate()
	add_child(_sandbox)
	var start: PackedFloat64Array = _environment("KEYS_START", "").split_floats(",", false)
	if start.size() >= 3:
		_sandbox.aircraft.place(Vector2(start[0], start[1]), start[2])
		if start.size() == 4:
			_lift(_sandbox.aircraft.flight, start[3])
		_sandbox.camera_rig.snap()
		if _sandbox.wide_land != null:
			_sandbox.wide_land.prepare(_sandbox.aircraft.flight.position)


static func _lift(flight: FlightModel, height: float) -> void:
	flight.position.y = height
	if flight.airframe is SegmentDynamics:
		var motion: FlightMotion = FlightMotion.of(flight)
		for i: int in 3:
			motion.segments[i] *= HighAir.stretch(height)
		flight.set_motion(motion)


func _physics_process(delta: float) -> void:
	_time += delta
	if _sandbox.aircraft == null:
		return
	var flight: FlightModel = _sandbox.aircraft.flight
	while not _events.is_empty():
		var next: PackedStringArray = _events[0]
		if _time < next[0].to_float() or flight.speed < next[3].to_float():
			break
		_press(next[2], next[1] == "+")
		print("%6.2f  %s %s" % [_time, "press" if next[1] == "+" else "release", next[2]])
		_events.remove_at(0)
	if _time >= 0.0 and _time - _logged >= LOG_S - 0.001:
		_logged = _time
		_log(flight)
	if _time > _seconds:
		get_tree().quit()


static func _press(key_name: String, is_pressed: bool) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = OS.find_keycode_from_string(key_name.replace("_", " "))
	event.keycode = event.physical_keycode
	event.pressed = is_pressed
	Input.parse_input_event(event)


func _log(flight: FlightModel) -> void:
	var physics: SegmentDynamics = flight.airframe as SegmentDynamics
	var text: String = (
		"%6.2f  %5.1f m/s  height %6.1f  energy %6.1f  pitch %5.1f  bank %6.1f  heading %5.1f  climb %5.1f  at %5.0f %5.0f"
		% [
			_time,
			flight.speed,
			flight.position.y,
			flight.position.y + flight.speed * flight.speed / (2.0 * AirframeSizing.GRAVITY),
			flight.pitch,
			flight.bank,
			flight.heading,
			flight.vertical_speed,
			flight.position.x,
			flight.position.z,
		]
	)
	if physics != null:
		text += (
			"  g %4.1f  attack %5.1f  stall %.2f %.2f  power %3.0f%%  %4.0f rpm  thrust %6.0f N  loops %d"
			% [
				physics.load_factor,
				rad_to_deg(physics.attack),
				physics.stall_left,
				physics.stall_right,
				physics.plant.power * 100.0,
				physics.plant.rpm(),
				physics.plant.thrust,
				physics.loops_flown,
			]
		)
	print(text)


static func _environment(key: String, fallback: String) -> String:
	return OS.get_environment(key) if OS.has_environment(key) else fallback
