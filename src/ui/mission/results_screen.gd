# SPDX-License-Identifier: GPL-2.0-only
## Mission results (M3-07): outcome and reason, stars with the reasons that earned them, kills,
## time and credits; Retry reloads the mission, Continue returns to the main menu (campaign map
## from M5). Shown RESULTS_DELAY_S after the mission ends (the HUD banner and explosions play
## first); the tree is then paused and the pause menu disabled.
class_name ResultsScreen
extends CanvasLayer

## Emitted before every scene change (tests and probes follow the flow through it).
signal navigation_requested(path: String)

signal shown(result: MissionResult)

const MAIN_MENU: String = "res://src/ui/main_menu/main_menu.tscn"
const RESULTS_DELAY_S: float = 2.5
## Gap between the star sounds of the results screen.
const STAR_SOUND_GAP_S: float = 0.35
const LAYER: int = 60
## Translation keys of MissionResult.reason, in enum order.
const REASON_KEYS: PackedStringArray = [
	"RESULT_REASON_PRIMARY_DONE",
	"RESULT_REASON_PRIMARY_FAILED",
	"RESULT_REASON_ALL_LOST",
	"RESULT_REASON_TIME_UP",
	"RESULT_REASON_ABORTED",
]
## Star reasons from MissionDirector (and the layout probe) to translation keys; unknown ones are capitalised.
const STAR_REASON_KEYS: Dictionary[String, String] = {
	"primary objective completed": "STAR_PRIMARY",
	"all secondary objectives completed": "STAR_SECONDARY",
	"all secondaries completed": "STAR_SECONDARY",
	"all_secondaries": "STAR_SECONDARY",
	"bonus objective completed": "STAR_BONUS",
	"no_damage": "STAR_NO_DAMAGE",
}

## False in tests: scene changes are only reported via `navigation_requested`.
var navigate: bool = true
var result: MissionResult
var retry_button: Button
var continue_button: Button
var lines: PackedStringArray = PackedStringArray()

var _root: Control
var _box: VBoxContainer


func _ready() -> void:
	InputActions.install()
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	_box = UiKit.centered_panel(self, "Results", 720.0)
	_root = get_node(^"Results")
	_root.visible = false
	var controller: MissionController = get_parent().get_node_or_null(^"MissionController") as MissionController
	if controller != null:
		controller.mission_finished.connect(_on_mission_finished)


func is_showing() -> bool:
	return _root.visible


## Text lines of the results panel (tested): outcome, reason, stars, star reasons, kills, time, credits.
static func result_lines(r: MissionResult) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	out.append(_t("RESULT_COMPLETE" if r.succeeded() else "RESULT_FAILED"))
	out.append(_t(REASON_KEYS[r.reason]))
	out.append(MissionHud.stars_text(r.stars))
	for reason: String in r.star_reasons:
		out.append("★ " + star_reason_text(reason))
	out.append(_t("RESULT_KILLS") % r.kills)
	out.append(_t("RESULT_TIME") % MissionHud.format_time(r.time_s))
	if r.campaign_error != OK:
		out.append(_t("RESULT_NOT_SAVED") % error_string(r.campaign_error))
	else:
		out.append(_t("RESULT_CREDITS") % (r.campaign_credits if r.campaign_credits >= 0 else r.credits))
	return out


func show_result(p_result: MissionResult) -> void:
	result = p_result
	lines = result_lines(result)
	for child: Node in _box.get_children():
		child.queue_free()
	for i: int in lines.size():
		_box.add_child(UiKit.label(lines[i], _line_variation(i, lines[i])))
	var buttons: HBoxContainer = UiKit.hbox()
	_box.add_child(buttons)
	retry_button = UiKit.button(tr("RESULT_RETRY"), retry)
	continue_button = UiKit.button(tr("RESULT_CONTINUE"), continue_to_menu, UiSounds.CONFIRM)
	buttons.add_child(continue_button)
	buttons.add_child(retry_button)
	var pause_menu: PauseMenu = get_parent().get_node_or_null(^"PauseMenu") as PauseMenu
	if pause_menu != null:
		pause_menu.enabled = false
	GameClock.set_paused(true)
	_root.visible = true
	UiKit.focus_chain([continue_button, retry_button])
	_play_stars(result.stars)
	shown.emit(result)


## Translated text of one star reason.
static func star_reason_text(reason: String) -> String:
	if STAR_REASON_KEYS.has(reason):
		return _t(STAR_REASON_KEYS[reason])
	return reason.capitalize()


static func _t(key: String) -> String:
	return String(TranslationServer.translate(key))


## Outcome as a heading, stars and credits in Objective yellow (rewards), the rest as body text.
static func _line_variation(index: int, line: String) -> StringName:
	if index == 0:
		return UiTheme.HEADING
	var credits_prefix: String = _t("RESULT_CREDITS").get_slice("%", 0)
	if line.begins_with("★") or line.begins_with("☆") or line.begins_with(credits_prefix):
		return UiTheme.REWARD
	return &""


## Star sounds, one per earned star, rising (the results screen runs while the tree is paused).
func _play_stars(stars: int) -> void:
	for n: int in range(1, stars + 1):
		get_tree().create_timer(STAR_SOUND_GAP_S * n, true).timeout.connect(UiSounds.play.bind(UiSounds.star(n)))


func retry() -> void:
	GameClock.set_paused(false)
	_go(get_parent().scene_file_path, SceneRouter.current_params)


func continue_to_menu() -> void:
	GameClock.set_paused(false)
	_go(CampaignMap.exit_path(SceneRouter.current_params), CampaignMap.exit_params(SceneRouter.current_params))


func _unhandled_input(event: InputEvent) -> void:
	if is_showing() and (event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(InputActions.PAUSE)):
		get_viewport().set_input_as_handled()
		continue_to_menu()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and is_showing():
		continue_to_menu()


func _on_mission_finished(p_result: MissionResult) -> void:
	get_tree().create_timer(RESULTS_DELAY_S, true).timeout.connect(show_result.bind(p_result))


## Scene change through SceneRouter; `navigate = false` only reports it (tests).
func _go(path: String, params: Dictionary = {}) -> void:
	navigation_requested.emit(path)
	if navigate:
		SceneRouter.goto(path, params)
