# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Scene transitions with asynchronous loading and a loading overlay (autoload `SceneRouter`).
##
## Usage: SceneRouter.goto("res://.../mission_root.tscn", {"mission_id": &"m01"})
## The target scene reads its parameters from `SceneRouter.current_params`.
extends Node

signal scene_changed(path: String)
signal load_failed(path: String, error: Error)

## Parameters passed to the scene being shown (read-only for the scene).
var current_params: Dictionary = {}

var _pending_path: String = ""
var _pending_params: Dictionary = {}
var _overlay: CanvasLayer
var _progress: ProgressBar


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_overlay()
	set_process(false)


## Starts loading `path` in the background; replaces the current scene when done.
## Returns ERR_BUSY if a load is already running.
func goto(path: String, params: Dictionary = {}) -> Error:
	if is_loading():
		return ERR_BUSY
	if not ResourceLoader.exists(path, "PackedScene"):
		load_failed.emit(path, ERR_FILE_NOT_FOUND)
		return ERR_FILE_NOT_FOUND
	var err: Error = ResourceLoader.load_threaded_request(path, "PackedScene")
	if err != OK:
		load_failed.emit(path, err)
		return err
	_pending_path = path
	_pending_params = params.duplicate(true)
	_progress.value = 0.0
	_overlay.visible = true
	set_process(true)
	return OK


func is_loading() -> bool:
	return not _pending_path.is_empty()


func _process(_delta: float) -> void:
	var progress: Array = []
	var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(_pending_path, progress)
	match status:
		ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			if not progress.is_empty():
				var fraction: float = progress[0]
				_progress.value = fraction * 100.0
		ResourceLoader.THREAD_LOAD_LOADED:
			_finish_load()
		_:
			_fail_load(ERR_CANT_OPEN)


func _finish_load() -> void:
	var path: String = _pending_path
	var packed: PackedScene = ResourceLoader.load_threaded_get(path) as PackedScene
	_reset_pending()
	if packed == null:
		load_failed.emit(path, ERR_INVALID_DATA)
		return
	current_params = _pending_params
	HomeSide.apply(HomeSide.of(current_params))
	var err: Error = get_tree().change_scene_to_packed(packed)
	if err != OK:
		load_failed.emit(path, err)
		return
	scene_changed.emit(path)


func _fail_load(err: Error) -> void:
	var path: String = _pending_path
	_reset_pending()
	push_error("SceneRouter: failed to load %s (%s)" % [path, error_string(err)])
	load_failed.emit(path, err)


func _reset_pending() -> void:
	_pending_path = ""
	_overlay.visible = false
	set_process(false)


func _build_overlay() -> void:
	_overlay = CanvasLayer.new()
	_overlay.layer = 100
	_overlay.visible = false
	var background: ColorRect = ColorRect.new()
	background.color = Color(0.0549, 0.0902, 0.149, 1.0)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(background)
	_progress = ProgressBar.new()
	_progress.set_anchors_preset(Control.PRESET_CENTER)
	_progress.custom_minimum_size = Vector2(600.0, 24.0)
	_progress.position = Vector2(-300.0, -12.0)
	_overlay.add_child(_progress)
	add_child(_overlay)
