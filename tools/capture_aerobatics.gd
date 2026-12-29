# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Contact sheet of a figure flown with the real keys in a running mission (M8-86), to see what the pilot sees:
##   CAPTURE_FIGURE=loop CAPTURE_AIRCRAFT=blue_fighter_t1 CAPTURE_OUT=/tmp/loop.png xvfb-run -a godot \
##     --rendering-driver opengl3 --resolution 960x540 --fixed-fps 60 --path . \
##     res://tools/capture_aerobatics.tscn -- --slim
## CAPTURE_FIGURE: loop = full power, top speed, stick back; glide = engine off after a second, on again after eight.
## CAPTURE_EVERY = ticks between two of the 16 pictures (60). Prints the state of the flight with every picture.
extends Node

const SCENE: String = "res://src/mission/mission_sandbox.tscn"
const MISSION: String = "res://content/missions/m00/mission.tres"
const START_FRAME: int = 40
const HEIGHT: float = 500.0
const PICTURES: int = 16
const COLUMNS: int = 4
const PICTURE: Vector2i = Vector2i(480, 270)

var _frames: int = 0
var _sandbox: FlightSandbox
var _figure: String = _environment("CAPTURE_FIGURE", "loop")
var _every: int = maxi(_environment("CAPTURE_EVERY", "60").to_int(), 1)
var _pictures: Array[Image] = []


func _ready() -> void:
	Settings.set_value(&"controls", &"flight_view", &"behind")
	SceneRouter.current_params = {
		MissionController.PARAMS_KEY: MISSION,
		MissionController.AIRCRAFT_KEY:
		"res://content/aircraft/%s.tres" % _environment("CAPTURE_AIRCRAFT", "blue_fighter_t1"),
	}
	_sandbox = (load(SCENE) as PackedScene).instantiate()
	add_child(_sandbox)


func _process(_delta: float) -> void:
	_frames += 1
	if _frames == START_FRAME:
		_begin()
	var since: int = _frames - START_FRAME
	if since < 0:
		return
	_fly(since)
	if since % _every == 0:
		_photograph()
	if _pictures.size() == PICTURES:
		_save()
		get_tree().quit()


func _begin() -> void:
	var flight: FlightModel = _sandbox.aircraft.flight
	flight.position.y = HEIGHT
	if _figure == "loop":
		flight.speed = flight.def.max_speed
		Input.action_press(InputActions.THRUST_MORE)


func _fly(since: int) -> void:
	if _figure == "loop" and since == 60:
		Input.action_press(InputActions.ALTITUDE_UP)
	if _figure == "glide":
		if since == 60 or since == 480:
			Input.action_press(InputActions.ENGINE)
		elif since == 70 or since == 490:
			Input.action_release(InputActions.ENGINE)
	if _sandbox.aircraft.flight.airframe.loops_flown > 0:
		Input.action_release(InputActions.ALTITUDE_UP)


func _photograph() -> void:
	var picture: Image = get_viewport().get_texture().get_image()
	picture.resize(PICTURE.x, PICTURE.y)
	_pictures.append(picture)
	var flight: FlightModel = _sandbox.aircraft.flight
	var plant: PowerPlant = flight.airframe.power_plant()
	var text: String = (
		"%2d  speed %3.0f  height %4.0f  pitch %4.0f  bank %4.0f  heading %3.0f  climb %4.0f  loops %d"
		% [
			_pictures.size(),
			flight.speed,
			flight.position.y,
			flight.pitch,
			flight.bank,
			flight.heading,
			flight.vertical_speed,
			flight.airframe.loops_flown,
		]
	)
	if plant != null:
		text += "  rpm %4.0f  power %3.0f %%  ignition %.1f" % [plant.rpm(), plant.power * 100.0, plant.ignition]
	print(text)


func _save() -> void:
	var rows: int = ceili(PICTURES / float(COLUMNS))
	var sheet: Image = Image.create(PICTURE.x * COLUMNS, PICTURE.y * rows, false, _pictures[0].get_format())
	for i: int in _pictures.size():
		var place: Vector2i = Vector2i(i % COLUMNS, i / COLUMNS) * PICTURE
		sheet.blit_rect(_pictures[i], Rect2i(Vector2i.ZERO, PICTURE), place)
	sheet.save_png(_environment("CAPTURE_OUT", "/tmp/aerobatics.png"))


static func _environment(key: String, fallback: String) -> String:
	return OS.get_environment(key) if OS.has_environment(key) else fallback
