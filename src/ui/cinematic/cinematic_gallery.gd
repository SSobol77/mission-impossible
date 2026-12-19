# SPDX-License-Identifier: GPL-2.0-only
## Replay list of the campaign cinematics the player has seen (M7-11), opened from the campaign map.
## One button per cinematic in story order (its translated title); Back (or Esc / gamepad B) closes.
## The list scrolls on short screens.
class_name CinematicGallery
extends PanelContainer

signal chosen(id: StringName)
signal closed

var ids: Array[StringName] = []
## Replay buttons in list order, then Back.
var buttons: Array[Button] = []
var back_button: Button


func _init(p_ids: Array[StringName]) -> void:
	ids = p_ids.duplicate()


func _ready() -> void:
	name = "CinematicGallery"
	custom_minimum_size = Vector2(640, 0)
	var box: VBoxContainer = UiKit.vbox()
	add_child(box)
	var heading: Label = UiKit.label(tr("CAMPAIGN_CINEMATICS"), UiTheme.TITLE)
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(heading)
	var scroll: ScrollContainer = UiKit.scroll_area()
	scroll.custom_minimum_size = Vector2(0, 360)
	box.add_child(scroll)
	var list: VBoxContainer = UiKit.vbox()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for id: StringName in ids:
		var button: Button = UiKit.button(title_of(id), chosen.emit.bind(id), UiSounds.CONFIRM)
		button.name = "Replay_%s" % id
		list.add_child(button)
		buttons.append(button)
	back_button = UiKit.button(tr("CAMPAIGN_BACK"), close, UiSounds.BACK)
	back_button.name = "BackButton"
	box.add_child(back_button)
	var chain: Array[Button] = buttons.duplicate()
	chain.append(back_button)
	UiKit.focus_chain(chain)


## Translated title of a cinematic (its id when the file is missing).
static func title_of(id: StringName) -> String:
	var path: String = CinematicSchedule.path(id)
	if not ResourceLoader.exists(path):
		return String(id)
	var def: CinematicDef = load(path) as CinematicDef
	if def == null or def.title_key == &"":
		return String(id)
	return TranslationServer.translate(def.title_key)


func close() -> void:
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(InputActions.PAUSE):
		get_viewport().set_input_as_handled()
		close()
