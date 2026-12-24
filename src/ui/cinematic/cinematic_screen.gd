# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Cinematic screen (M7-11, docs/assets/12-vfx-animation-video.md §6): plays a queue of cinematics
## (`CinematicSchedule` ids) with subtitles, then opens the next screen.
## Params: `QUEUE_KEY` (Array of ids), `NEXT_KEY` (scene path, default the main menu),
## `NEXT_PARAMS_KEY` (Dictionary for it) and the campaign session (`CampaignService.PARAM`), which
## records every cinematic played or skipped as seen.
## Skip: hold for `HOLD_SKIP_S` - touch anywhere, mouse button, gamepad A/B/Start, keyboard
## Enter/Space/Esc. Any press shows the "hold to skip" hint with its progress bar; releasing early
## resets it, so a stray tap never skips.
class_name CinematicScreen
extends Control

## Emitted before every scene change (tests follow the flow through it).
signal navigation_requested(path: String)

const PATH: String = "res://src/ui/cinematic/cinematic_screen.tscn"
const MAIN_MENU: String = "res://src/ui/main_menu/main_menu.tscn"
const QUEUE_KEY: String = "cinematics"
const NEXT_KEY: String = "cinematic_next"
const NEXT_PARAMS_KEY: String = "cinematic_next_params"
const HOLD_SKIP_S: float = 1.0
## How long the skip hint stays after the last press.
const HINT_S: float = 2.5
const SKIP_ACTIONS: Array[StringName] = [&"ui_accept", &"ui_cancel", InputActions.PAUSE]

## False in tests: scene changes are only reported via `navigation_requested`.
var navigate: bool = true
var queue: Array[StringName] = []
var next_path: String = MAIN_MENU
var next_params: Dictionary = {}
var session: CampaignService
var player: CinematicPlayer
## Cinematic ids in the order they finished or were skipped (tests).
var played: Array[StringName] = []
var hold_s: float = 0.0
var hint_left_s: float = 0.0
var subtitle: Label
var speaker: Label
var title_card: Label
var skip_hint: Control
var skip_bar: ProgressBar

var _subtitle_box: PanelContainer
var _touches: Dictionary[int, bool] = {}
var _mouse_down: bool = false
var _left: bool = false


func _ready() -> void:
	InputActions.install()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_read_params(SceneRouter.current_params)
	_build_ui()
	_start_next()


func _read_params(params: Dictionary) -> void:
	var raw: Variant = params.get(QUEUE_KEY, [])
	if raw is Array:
		var ids: Array = raw
		for id: Variant in ids:
			queue.append(StringName(str(id)))
	var path: Variant = params.get(NEXT_KEY, MAIN_MENU)
	if path is String:
		next_path = path
	var more: Variant = params.get(NEXT_PARAMS_KEY, {})
	if more is Dictionary:
		next_params = more
	var active: Variant = params.get(CampaignService.PARAM)
	if active is CampaignService:
		session = active


func _build_ui() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.name = "Overlay"
	layer.layer = 40
	add_child(layer)
	var safe: SafeAreaMargin = SafeAreaMargin.new()
	safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(safe)
	var column: VBoxContainer = UiKit.vbox()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(column)
	title_card = UiKit.label("", UiTheme.TITLE)
	title_card.name = "TitleCard"
	title_card.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	title_card.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	column.add_child(title_card)
	_subtitle_box = PanelContainer.new()
	_subtitle_box.name = "Subtitle"
	_subtitle_box.theme_type_variation = UiTheme.HUD_PANEL
	_subtitle_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_subtitle_box.visible = false
	column.add_child(_subtitle_box)
	var lines: VBoxContainer = UiKit.vbox()
	_subtitle_box.add_child(lines)
	speaker = UiKit.label("", UiTheme.HUD_SMALL)
	speaker.name = "Speaker"
	subtitle = UiKit.label("", UiTheme.HUD)
	subtitle.name = "SubtitleText"
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle.custom_minimum_size = Vector2(720, 0)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lines.add_child(speaker)
	lines.add_child(subtitle)
	var hint_row: HBoxContainer = UiKit.hbox()
	hint_row.name = "SkipHint"
	hint_row.size_flags_horizontal = Control.SIZE_SHRINK_END
	hint_row.modulate.a = 0.0
	skip_hint = hint_row
	column.add_child(hint_row)
	var hint_label: Label = UiKit.label(tr("CINEMATIC_HOLD_TO_SKIP"), UiTheme.HUD_SMALL)
	hint_row.add_child(hint_label)
	skip_bar = ProgressBar.new()
	skip_bar.name = "SkipBar"
	skip_bar.custom_minimum_size = Vector2(160, 16)
	skip_bar.max_value = HOLD_SKIP_S
	skip_bar.show_percentage = false
	skip_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hint_row.add_child(skip_bar)


## Plays the next queued cinematic, or leaves when the queue is empty or a file is missing.
func _start_next() -> void:
	_clear_player()
	while not queue.is_empty():
		var id: StringName = queue.pop_front()
		var path: String = CinematicSchedule.path(id)
		var def: CinematicDef = load(path) as CinematicDef if ResourceLoader.exists(path) else null
		if def == null:
			push_warning("CinematicScreen: no cinematic %s" % id)
			_mark_seen(id)
			continue
		player = CinematicPlayer.new()
		player.name = "Cinematic"
		add_child(player)
		move_child(player, 0)
		player.setup(def)
		player.line_changed.connect(show_line)
		player.finished.connect(_on_finished)
		player.play()
		return
	_leave()


func _clear_player() -> void:
	if player != null:
		remove_child(player)
		player.queue_free()
		player = null
	show_line(&"", &"", CinematicLineDef.Style.SUBTITLE)


func show_line(text_key: StringName, speaker_key: StringName, style: CinematicLineDef.Style) -> void:
	var text: String = tr(text_key) if text_key != &"" else ""
	if style == CinematicLineDef.Style.TITLE:
		title_card.text = text
		return
	if text == "":
		title_card.text = ""
	subtitle.text = text
	speaker.text = tr(speaker_key) if speaker_key != &"" else ""
	speaker.visible = speaker.text != ""
	_subtitle_box.visible = text != ""


func _on_finished() -> void:
	if player == null:
		return
	var id: StringName = player.def.id
	played.append(id)
	_mark_seen(id)
	_start_next.call_deferred()


func skip() -> void:
	hold_s = 0.0
	if player != null:
		player.skip()


func _mark_seen(id: StringName) -> void:
	if session != null:
		var err: Error = session.mark_cinematic_seen(id)
		if err != OK:
			push_warning("CinematicScreen: could not save cinematic %s: %s" % [id, error_string(err)])


func _leave() -> void:
	if _left:
		return
	_left = true
	navigation_requested.emit(next_path)
	if navigate:
		SceneRouter.goto(next_path, next_params)


func _process(delta: float) -> void:
	update_skip(delta, _held())


## Advances the hold-to-skip state: `held` true for `HOLD_SKIP_S` skips the cinematic.
func update_skip(delta: float, held: bool) -> void:
	if held:
		hint_left_s = HINT_S
		hold_s += delta
		if hold_s >= HOLD_SKIP_S:
			skip()
	else:
		hold_s = 0.0
		hint_left_s = maxf(0.0, hint_left_s - delta)
	skip_bar.value = hold_s
	skip_hint.modulate.a = clampf(hint_left_s / 0.5, 0.0, 1.0)


func _held() -> bool:
	if not _touches.is_empty() or _mouse_down:
		return true
	for action: StringName in SKIP_ACTIONS:
		if InputMap.has_action(action) and Input.is_action_pressed(action):
			return true
	return false


func _gui_input(event: InputEvent) -> void:
	var touch: InputEventScreenTouch = event as InputEventScreenTouch
	if touch != null:
		if touch.pressed:
			_touches[touch.index] = true
		else:
			_touches.erase(touch.index)
		accept_event()
		return
	var mouse: InputEventMouseButton = event as InputEventMouseButton
	if mouse != null and mouse.button_index == MOUSE_BUTTON_LEFT:
		_mouse_down = mouse.pressed
		accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		skip()
