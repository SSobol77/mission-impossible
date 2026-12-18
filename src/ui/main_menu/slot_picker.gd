# SPDX-License-Identifier: GPL-2.0-only
## Save slot selection (M5-09): one button per slot with its campaign summary (missions completed,
## credits, sectors held) or "Empty — new campaign". An unreadable slot is shown with its error
## and cannot be chosen, so a damaged save is never overwritten from the menu.
class_name SlotPicker
extends PanelContainer

signal slot_chosen(slot: int)
signal closed

const SLOTS: PackedInt32Array = [1, 2, 3]
const CAMPAIGN: String = "res://content/campaign/blue_campaign.tres"

## The slot storage (the SaveService autoload by default; tests pass their own).
var store: SlotStore
var buttons: Array[Button] = []
var back_button: Button

var _box: VBoxContainer


func _init(p_store: SlotStore = null) -> void:
	store = p_store


func _ready() -> void:
	if store == null:
		store = SaveService
	name = "SlotPicker"
	custom_minimum_size = Vector2(760, 0)
	_box = UiKit.vbox()
	add_child(_box)
	refresh()


## Summary of one slot: {"ok": bool, "empty": bool, "text": String}. Reading never writes.
static func describe(slot_store: SlotStore, slot: int, campaign: CampaignDef) -> Dictionary:
	var data: SaveData = slot_store.load_slot(slot)
	if data == null:
		if slot_store.last_error == ERR_FILE_NOT_FOUND:
			return {"ok": true, "empty": true, "text": TranslationServer.translate("SLOT_EMPTY")}
		return {
			"ok": false,
			"empty": false,
			"text": TranslationServer.translate("SLOT_ERROR") % error_string(slot_store.last_error),
		}
	var state: CampaignState = CampaignState.from_dict(data.campaign)
	if state == null:
		return {
			"ok": false,
			"empty": false,
			"text": TranslationServer.translate("SLOT_ERROR") % error_string(ERR_INVALID_DATA),
		}
	var held: int = campaign.owners(state).values().count(CampaignDef.BLUE)
	var text: String = TranslationServer.translate("SLOT_SUMMARY") % [state.stars.size(), state.credits, held]
	return {"ok": true, "empty": false, "text": text}


## Rebuilds the slot buttons from the current files.
func refresh() -> void:
	for child: Node in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	buttons.clear()
	_box.add_child(UiKit.label("MENU_SLOTS", UiTheme.HEADING))
	var campaign: CampaignDef = load(CAMPAIGN)
	for slot: int in SLOTS:
		var info: Dictionary = describe(store, slot, campaign)
		var text: String = "%s  ·  %s" % [TranslationServer.translate("SLOT_TITLE") % slot, info["text"]]
		var button: Button = UiKit.button(text, _choose.bind(slot), UiSounds.CONFIRM)
		button.name = "Slot%d" % slot
		button.disabled = not info["ok"]
		button.custom_minimum_size = Vector2(0, 86)
		_box.add_child(button)
		buttons.append(button)
	back_button = UiKit.button("CAMPAIGN_BACK", close, UiSounds.BACK)
	back_button.name = "BackButton"
	_box.add_child(back_button)
	var chain: Array[Button] = []
	for button: Button in buttons:
		if not button.disabled:
			chain.append(button)
	chain.append(back_button)
	UiKit.focus_chain(chain)


func focus_first() -> void:
	for button: Button in buttons:
		if not button.disabled:
			button.grab_focus()
			return
	back_button.grab_focus()


func close() -> void:
	closed.emit()


func _choose(slot: int) -> void:
	slot_chosen.emit(slot)
