# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Flight log of the slim version (M8-105, docs/17-flight-physics.md §11): what stick, controls, aircraft and picture
## did in every tick and frame, so that a shake or a stick without an answer can be found afterwards. Written to
## `folder()`, next to the game; every flight clears the log of the one before (M8-108). Nothing is sent anywhere.
## Reads only; the flight does not know it.
##
## Text in lines, unpacked with gzip: `#` facts about the build, `T` a tick (TICK), `F` a frame (FRAME), `E` something
## that `FlightWatch` found (time, what, how much), `K` a key of the flight, the keyboard itself, or MOUSE: the mouse
## takes the stick or lets go of it (time, action, 1/0).
class_name FlightRecorder
extends Node

## State of flight and controls that is logged: the work item that changed them last.
const PHYSICS: String = "M8-109"
## Name of the log; further parts of the same flight get a number. OLD_DIR = place of the logs until M8-107, and for a
## game whose own folder cannot be written.
const LOG: String = "flight_log"
const OLD_DIR: String = "user://flight_logs"
const GROUP: StringName = &"flight_recorder"
const MOUSE: StringName = &"mouse"
const TICK: String = (
	"T,time_s,stick_roll,stick_pitch,pedals,trim,lever,power,engine,autopilot,speed_kmh,height_m,climb_ms,extra_climb_ms,"
	+ "pitch_deg,bank_deg,heading_deg,path_deg,pitch_rate,yaw_rate,roll_rate,aileron,elevator_deg,rudder,attack_deg,"
	+ "slip_deg,stall_left,stall_right,load_g,buffet,x_m,z_m"
)
const KEY: String = "K,time_s,action,is_on"
const FRAME: String = "F,time_s,frame_ms,camera_shake,aircraft_x_px,aircraft_y_px"
## Lines go to the disk this often, so that a crash loses little; a flight longer than PART_S goes on in a new file.
const FLUSH_S: float = 1.0
const PART_S: float = 600.0

var aircraft: Aircraft
var camera_rig: CameraRig
## File that is written now.
var path: String = ""

var _file: FileAccess
var _lines: PackedStringArray = []
var _time: float = 0.0
var _flushed: float = 0.0
var _begun: float = 0.0
## Parts of this flight so far.
var _parts: int = 0
var _watch: FlightWatch = FlightWatch.new()
var _has_mouse: bool = false
## Task that packs the part before this one, -1 = none.
var _packing: int = -1


## The recorder of a flight, or null where nobody needs one: only the segment physics on computers is logged, and no
## automatic run.
static func create(p_aircraft: Aircraft, rig: CameraRig) -> FlightRecorder:
	if not SlimBuild.has_new_flight() or DisplayServer.get_name() == "headless":
		return null
	var recorder: FlightRecorder = FlightRecorder.new()
	recorder.aircraft = p_aircraft
	recorder.camera_rig = rig
	return recorder


func _ready() -> void:
	name = "FlightRecorder"
	add_to_group(GROUP)
	# After everything that moves the aircraft and the camera.
	process_physics_priority = 1000
	process_priority = 1000


func _physics_process(delta: float) -> void:
	_time += delta
	var physics: SegmentDynamics = aircraft.flight.airframe as SegmentDynamics
	if physics == null or aircraft.is_destroyed():
		return
	if _file == null:
		_begin()
	if _file == null:
		return
	_note_mouse()
	_lines.append("T," + row(_time, aircraft, physics))
	for found: Array in _watch.tick(_time, aircraft.last_intent, physics.pack(), physics.buffet()):
		_note(found)
	if _time - _flushed >= FLUSH_S:
		_flush()
	if _time - _begun >= PART_S:
		_close()
		_wait()
		# Packing a long part takes longer than a frame.
		_packing = WorkerThreadPool.add_task(pack.bind(path), false, "flight log")


func _process(delta: float) -> void:
	if _file == null or camera_rig == null:
		return
	var camera: Camera3D = camera_rig.camera
	var place: Vector3 = aircraft.get_global_transform_interpolated().origin
	var seen: Vector2 = Vector2.ZERO if camera.is_position_behind(place) else camera.unproject_position(place)
	_lines.append("F,%.3f,%.1f,%.3f,%.1f,%.1f" % [_time, delta * 1000.0, camera_rig.trauma, seen.x, seen.y])
	for found: Array in _watch.frame(_time, delta):
		_note(found)


## What the keyboard did, from `HeldKeys`.
func note_key(what: StringName, is_on: bool) -> void:
	if _file != null:
		_lines.append("K,%.3f,%s,%d" % [_time, what, int(is_on)])


## Tells when the mouse took the stick and when it let go, so that a log shows whose hand turned the aircraft (M8-109).
func _note_mouse() -> void:
	var source: DeviceInputSource = aircraft.input_source as DeviceInputSource
	var has_mouse: bool = source != null and source.mouse.is_active
	if has_mouse != _has_mouse:
		_has_mouse = has_mouse
		note_key(MOUSE, has_mouse)


## One tick as text, in the order of TICK.
static func row(time: float, of: Aircraft, physics: SegmentDynamics) -> String:
	var flight: FlightModel = of.flight
	var intent: ControlIntent = of.last_intent
	var state: PackedFloat32Array = physics.pack()
	var values: PackedFloat64Array = [
		time,
		intent.steer.x,
		intent.pitch,
		intent.yaw,
		intent.trim,
		flight.throttle,
		physics.plant.power,
		float(physics.plant.is_running()),
		float(intent.autopilot),
		flight.speed * 3.6,
		flight.position.y,
		flight.vertical_speed,
		physics.extra_climb,
		flight.pitch,
		flight.bank,
		flight.heading,
		physics.path_pitch(flight),
		rad_to_deg(state[3]),
		rad_to_deg(state[4]),
		rad_to_deg(state[5]),
		state[6],
		rad_to_deg(state[7]),
		state[8],
		rad_to_deg(physics.attack),
		rad_to_deg(physics.slip),
		physics.stall_left,
		physics.stall_right,
		physics.load_factor,
		physics.buffet(),
		flight.position.x,
		flight.position.z,
	]
	var texts: PackedStringArray = []
	for value: float in values:
		texts.append(String.num(value, 3))
	return ",".join(texts)


## Ends the file and packs it. The flight goes on in a new one. Returns its path, "" without a flight.
func finish() -> String:
	_wait()
	if _file == null:
		return ""
	_close()
	return pack(path)


## Replaces a log by its packed form.
static func pack(plain: String) -> String:
	var packed: String = plain + ".gz"
	var file: FileAccess = FileAccess.open(packed, FileAccess.WRITE)
	if file == null:
		return plain
	var is_whole: bool = file.store_buffer(FileAccess.get_file_as_bytes(plain).compress(FileAccess.COMPRESSION_GZIP))
	file.close()
	if not is_whole:
		DirAccess.remove_absolute(packed)
		return plain
	DirAccess.remove_absolute(plain)
	return packed


## Folder of the game on the disk, where its installer put it; for a run from the editor, or a folder that cannot be
## written, the one of its data.
static func folder() -> String:
	var own: String = OS.get_executable_path().get_base_dir()
	if OS.has_feature("template") and can_write(own):
		return own
	return ProjectSettings.globalize_path(OLD_DIR)


static func can_write(place: String) -> bool:
	var probe: String = place.path_join(LOG + ".tmp")
	var file: FileAccess = FileAccess.open(probe, FileAccess.WRITE)
	if file == null:
		return false
	file.close()
	DirAccess.remove_absolute(probe)
	return true


## Deletes the logs of earlier flights in `place`, and nothing else there.
static func clear(place: String) -> void:
	if not DirAccess.dir_exists_absolute(place):
		return
	for file: String in DirAccess.get_files_at(place):
		if is_log(file):
			DirAccess.remove_absolute(place.path_join(file))


## Names of this version and those until M8-107 (flight_20270102-020553_blue_fighter_t1.csv.gz), no other file.
static func is_log(file: String) -> bool:
	return RegEx.create_from_string("^flight_(log(_\\d+)?|\\d{8}-\\d{6}_\\w+)\\.csv(\\.gz)?$").search(file) != null


func _begin() -> void:
	var place: String = folder()
	if _parts == 0:
		clear(OLD_DIR)
		clear(place)
	DirAccess.make_dir_recursive_absolute(place)
	_parts += 1
	path = place.path_join(LOG + ("" if _parts == 1 else "_%d" % _parts) + ".csv")
	_file = FileAccess.open(path, FileAccess.WRITE)
	_begun = _time
	if _file == null:
		push_warning("FlightRecorder: cannot write %s" % path)
		set_physics_process(false)
		set_process(false)
		return
	var tier: String = QualityProfile.Tier.keys()[Quality.current_tier()]
	var facts: Dictionary[String, String] = Diagnostics.collect(tier)
	facts["aircraft"] = str(aircraft.definition.id)
	facts["physics"] = PHYSICS
	facts["mouse_flight"] = str(Settings.get_value(&"controls", &"mouse_flight"))
	facts["started"] = Time.get_datetime_string_from_system()
	for key: String in facts:
		_lines.append("# %s: %s" % [key, facts[key]])
	_lines.append(TICK)
	_lines.append(FRAME)
	_lines.append(KEY)


func _close() -> void:
	_flush()
	_file.close()
	_file = null


func _wait() -> void:
	if _packing >= 0:
		WorkerThreadPool.wait_for_task_completion(_packing)
	_packing = -1


func _note(found: Array) -> void:
	_lines.append("E,%.3f,%s,%.2f" % [_time, found[0], found[1]])


func _flush() -> void:
	_flushed = _time
	if _lines.is_empty():
		return
	_file.store_string("\n".join(_lines) + "\n")
	_file.flush()
	_lines.clear()


func _exit_tree() -> void:
	finish()
