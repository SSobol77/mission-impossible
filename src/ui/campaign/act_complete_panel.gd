# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Act-complete screen (M5-08, docs/06-controls-ux.md §3; window of M8-20): shown once on the campaign map after the
## first completion of an act's finale. Names the completed act, the aircraft its finale unlocked
## (available in the hangar from the next act on) and the next act. Continue (or Back) closes it.
class_name ActCompletePanel
extends Control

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
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var compact: bool = UiScreenTheme.is_compact(get_viewport_rect().size)
	var window: MenuWindow = MenuWindow.new(MenuWindow.Style.DIALOG, compact)
	window.title_width = MenuWindow.LONG_TITLE_WIDTH
	window.set_title("CAMPAIGN_ACT_COMPLETE")
	window.set_star(true)
	window.set_tab(String(act.title_key), "finale_tab")
	var box: VBoxContainer = UiKit.vbox(UiScreenTheme.small(UiDialogTheme.COLUMN, compact))
	if not unlocked.is_empty():
		box.add_child(_line(tr("CAMPAIGN_UNLOCKED"), UiReportTheme.HEADING, compact))
		for id: StringName in unlocked:
			var label: Label = _line(aircraft_name(id), UiReportTheme.EPILOGUE, compact)
			unlock_labels.append(label)
			box.add_child(label)
	if next_act != null:
		box.add_child(_line(tr("CAMPAIGN_NEXT_ACT") % tr(next_act.title_key), UiReportTheme.LINE, compact))
	if box.get_child_count() == 0:
		box.add_child(_line(tr(act.title_key), UiReportTheme.EPILOGUE, compact))
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	var panel: PanelContainer = PanelContainer.new()
	panel.theme_type_variation = UiScreenTheme.small(UiReportTheme.REPORT_BOX, compact)
	panel.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	panel.add_child(box)
	window.set_content(panel)
	add_child(window)
	# After the last act (M7-05) the panel leads to the campaign end sequence and the credits.
	var label_key: String = "CAMPAIGN_CONTINUE" if next_act != null else "CAMPAIGN_CREDITS_BUTTON"
	continue_button = DialogButton.make(
		tr(label_key), close, UiSounds.CONFIRM, UiDialogTheme.NEXT_BUTTON, "chevrons_right", "play"
	)
	continue_button.name = "ContinueButton"
	continue_button.custom_minimum_size.x = 380.0
	window.actions.add_child(continue_button)
	UiSounds.play(UiSounds.UNLOCK if not unlocked.is_empty() else UiSounds.CONFIRM)


static func _line(text: String, variation: StringName, compact: bool) -> Label:
	var out: Label = UiScreenTheme.label(text, UiScreenTheme.small(variation, compact))
	out.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return out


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
