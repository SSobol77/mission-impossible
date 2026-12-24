# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Records a dogfight sandbox clip with the player on autopilot (PR evidence, trailers).
## Run with Godot's movie writer, e.g.
##   xvfb-run -a godot --rendering-driver opengl3 --resolution 1280x720 --fixed-fps 30 \
##     --write-movie /tmp/dogfight.avi --path . res://tools/capture_dogfight.tscn
## Env: CAPTURE_SECONDS (default 25), CAPTURE_FIGHTERS (3), CAPTURE_AA (2), CAPTURE_DIFFICULTY (1),
## CAPTURE_MAP (id of a SkirmishMapDef), CAPTURE_SEED (2026), CAPTURE_LOCALE (HUD language). Quits after the given time.
## CAPTURE_HUD=0 hides all displays (pictures of the maps, assets/ui/maps/).
## Store stills (M8-05): CAPTURE_STILLS / CAPTURE_STILL_DIR / CAPTURE_STILL_PREFIX, see StillCapture.
extends Node

const SCENE: String = "res://src/mission/dogfight_sandbox.tscn"

var _seconds: float = 25.0
var _elapsed: float = 0.0
var _stills: StillCapture = StillCapture.from_env()


func _ready() -> void:
	_seconds = _env_float("CAPTURE_SECONDS", 25.0)
	var locale: String = OS.get_environment("CAPTURE_LOCALE")
	if locale != "" and Localization.has_locale(locale):
		TranslationServer.set_locale(Localization.godot_locale(locale))
	Rng.seed_mission(roundi(_env_float("CAPTURE_SEED", 2026.0)))
	SceneRouter.current_params = {
		DogfightDirector.PARAMS_KEY:
		{
			"map": OS.get_environment("CAPTURE_MAP"),
			"fighters": roundi(_env_float("CAPTURE_FIGHTERS", 3.0)),
			"aa_guns": roundi(_env_float("CAPTURE_AA", 2.0)),
			"difficulty": roundi(_env_float("CAPTURE_DIFFICULTY", 1.0)),
			"autopilot": true,
		}
	}
	var sandbox: FlightSandbox = (load(SCENE) as PackedScene).instantiate()
	sandbox.use_device_input = false
	add_child(sandbox)


func _process(delta: float) -> void:
	_elapsed += delta
	if OS.get_environment("CAPTURE_HUD") == "0":
		for layer: Node in find_children("*", "CanvasLayer", true, false):
			(layer as CanvasLayer).hide()
	_stills.update(_elapsed, get_viewport())
	if _elapsed >= _seconds or _stills.done():
		get_tree().quit()


static func _env_float(key: String, fallback: float) -> float:
	return OS.get_environment(key).to_float() if OS.has_environment(key) else fallback
