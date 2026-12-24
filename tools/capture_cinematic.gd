# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Plays one cinematic through CinematicScreen and quits when it ends (M7-11). Used with Godot's
## Movie Maker mode to capture the store trailer (VID-TRAILER, tools/capture_trailer.sh) or any
## campaign cinematic for review:
##   xvfb-run -a godot --rendering-driver opengl3 --resolution 1920x1080 --fixed-fps 60 \
##     --write-movie /tmp/trailer.avi --path . res://tools/capture_cinematic.tscn
## Env: CINEMATIC (id, default `trailer`), CAPTURE_TIER (low|medium|high, default high),
## CAPTURE_LOCALE (subtitle language, default en). Store stills (M8-05): CAPTURE_STILLS /
## CAPTURE_STILL_DIR / CAPTURE_STILL_PREFIX (StillCapture); quits after the last still.
extends Node

var _stills: StillCapture = StillCapture.from_env()
var _elapsed: float = 0.0


func _ready() -> void:
	var tier_name: String = OS.get_environment("CAPTURE_TIER")
	var tier: int = Quality.SETTING_NAMES.find(StringName(tier_name if tier_name != "" else "high"))
	Quality.set_session_tier(tier if tier >= 0 else QualityProfile.Tier.HIGH)
	var locale: String = OS.get_environment("CAPTURE_LOCALE")
	if locale != "" and Localization.has_locale(locale):
		TranslationServer.set_locale(Localization.godot_locale(locale))
	var id: String = OS.get_environment("CINEMATIC")
	SceneRouter.current_params = {CinematicScreen.QUEUE_KEY: [id if id != "" else String(CinematicSchedule.TRAILER)]}
	var scene: PackedScene = load(CinematicScreen.PATH)
	var screen: CinematicScreen = scene.instantiate() as CinematicScreen
	screen.navigate = false
	screen.navigation_requested.connect(func(_path: String) -> void: get_tree().quit())
	add_child(screen)


func _process(delta: float) -> void:
	if not _stills.enabled():
		return
	_elapsed += delta
	_stills.update(_elapsed, get_viewport())
	if _stills.done():
		get_tree().quit()
