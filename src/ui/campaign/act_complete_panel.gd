# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Act-complete screen (M5-08, docs/06-controls-ux.md §3): shown once on the campaign map after the
## first completion of an act's finale. Names the completed act, the aircraft its finale unlocked
## (available in the hangar from the next act on) and the next act. Continue (or Back) closes it.
class_name ActCompletePanel
extends PanelContainer

signal closed

const AIRCRAFT_PATH: String = "res://content/aircraft/%s.tres"

var act: CampaignActDef
var next_act: CampaignActDef
var unlocked: Array[StringName] = []
var continue_button: Button
## One label per unlocked aircraft (its translated name), in unlock order.
var unlock_labels: Array[Label] = []


func _init(p_act: CampaignActDef, p_next_act: CampaignActDef, p_unlocked: Array[StringName]) -> void:
	act = p_act
	next_act = p_next_act
	unlocked = p_unlocked.duplicate()


func _ready() -> void:
	name = "ActCompletePanel"
	custom_minimum_size = Vector2(760, 0)
	var box: VBoxContainer = UiKit.vbox()
	add_child(box)
	box.add_child(UiKit.label(tr("CAMPAIGN_ACT_COMPLETE"), UiTheme.DIM))
	box.add_child(UiKit.label(tr(act.title_key), UiTheme.TITLE))
	if not unlocked.is_empty():
		box.add_child(UiKit.label(tr("CAMPAIGN_UNLOCKED"), UiTheme.HEADING))
		for id: StringName in unlocked:
			var label: Label = UiKit.label(aircraft_name(id), UiTheme.REWARD)
			unlock_labels.append(label)
			box.add_child(label)
	if next_act != null:
		var next_line: Label = UiKit.label(tr("CAMPAIGN_NEXT_ACT") % tr(next_act.title_key), UiTheme.DIM)
		next_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(next_line)
	# After the last act (M7-05) the panel leads to the campaign end sequence and the credits.
	var label_key: String = "CAMPAIGN_CONTINUE" if next_act != null else "CAMPAIGN_CREDITS_BUTTON"
	continue_button = UiKit.button(tr(label_key), close, UiSounds.CONFIRM)
	continue_button.name = "ContinueButton"
	box.add_child(continue_button)
	UiSounds.play(UiSounds.UNLOCK if not unlocked.is_empty() else UiSounds.CONFIRM)


## Translated aircraft name for an AircraftDef id (the id itself when the resource is missing).
static func aircraft_name(id: StringName) -> String:
	var path: String = AIRCRAFT_PATH % id
	if not ResourceLoader.exists(path):
		return String(id)
	var def: AircraftDef = load(path) as AircraftDef
	if def == null or def.name_key == &"":
		return String(id)
	return TranslationServer.translate(def.name_key)


func close() -> void:
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(InputActions.PAUSE):
		get_viewport().set_input_as_handled()
		close()
