# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Save slot selection (M5-09, look of M8-15): one card per slot with its campaign numbers (missions
## completed, credits, sectors held) or "Empty — new campaign". An unreadable slot is shown with its error
## and cannot be chosen, so a damaged save is never overwritten from the menu. A chosen slot asks for the clan
## the player fights for (M8-35); the clan of a saved campaign has the focus, so one more press keeps it.
class_name SlotPicker
extends VBoxContainer

signal slot_chosen(slot: int, side: Team.Faction)
signal closed

const SLOTS: PackedInt32Array = [1, 2, 3]
const SIDES: Array[Team.Faction] = [Team.Faction.BLUE, Team.Faction.RED]
const CAMPAIGN: String = "res://content/campaign/blue_campaign.tres"
const ORNAMENT: String = "res://assets/ui/screens/ui_neu_menu_ornament.png"
const BACK_SIZE: Vector2 = Vector2(392, 87)


## What one slot holds.
class SlotInfo:
	extends RefCounted
	var is_readable: bool = true
	## Text of an empty or unreadable slot; "" for a campaign.
	var text: String = ""
	var missions: int = 0
	var mission_count: int = 0
	var credits: int = 0
	var sectors: int = 0
	var side: Team.Faction = Team.Faction.BLUE

	func has_campaign() -> bool:
		return text == ""


## The slot storage (the SaveService autoload by default; tests pass their own).
var store: SlotStore
var buttons: Array[Button] = []
## The two clans, while a chosen slot asks for one; empty on the list of slots.
var side_buttons: Array[Button] = []
var back_button: Button


func _init(p_store: SlotStore = null) -> void:
	store = p_store


func _ready() -> void:
	if store == null:
		store = SaveService
	name = "SlotPicker"
	refresh()


## Contents of one slot. Reading never writes.
static func describe(slot_store: SlotStore, slot: int, campaign: CampaignDef) -> SlotInfo:
	var info: SlotInfo = SlotInfo.new()
	var data: SaveData = slot_store.load_slot(slot)
	if data == null and slot_store.last_error == ERR_FILE_NOT_FOUND:
		info.text = TranslationServer.translate("SLOT_EMPTY")
		return info
	var state: CampaignState = CampaignState.from_dict(data.campaign) if data != null else null
	if state == null:
		var problem: Error = slot_store.last_error if data == null else ERR_INVALID_DATA
		info.is_readable = false
		info.text = TranslationServer.translate("SLOT_ERROR") % error_string(problem)
		return info
	info.missions = state.stars.size()
	info.mission_count = campaign.missions.size()
	info.credits = state.credits
	info.side = state.side
	info.sectors = campaign.owners(state).values().count(CampaignDef.BLUE)
	return info


## Rebuilds the cards from the current files.
func refresh() -> void:
	var compact: bool = _clear("MENU_SLOTS")
	var campaign: CampaignDef = load(CAMPAIGN)
	for slot: int in SLOTS:
		var card: SlotCard = SlotCard.new(slot, describe(store, slot, campaign), compact)
		card.pressed.connect(ask_side.bind(slot, card.info))
		add_child(card)
		buttons.append(card)
	_add_back(close, compact)


## Asks which clan the campaign in `slot` is flown for.
func ask_side(slot: int, info: SlotInfo) -> void:
	var compact: bool = _clear("SIDE_TITLE")
	for side: Team.Faction in SIDES:
		var card: SideCard = SideCard.new(side, info.has_campaign() and side == info.side, compact)
		card.pressed.connect(_choose.bind(slot, side))
		add_child(card)
		side_buttons.append(card)
	var note: Label = UiKit.label("SIDE_NOTE", UiScreenTheme.small(UiWindowTheme.CARD_DIM, compact))
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(note)
	_add_back(step_back, compact)
	side_buttons[SIDES.find(info.side)].grab_focus(true)


## From the question about the clan back to the slots; false when the slots are shown already.
func step_back() -> bool:
	if side_buttons.is_empty():
		return false
	refresh()
	focus_first()
	return true


## Empties the page and puts the heading; returns whether the screen is small.
func _clear(heading: String) -> bool:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	buttons.clear()
	side_buttons.clear()
	var compact: bool = UiScreenTheme.is_compact(get_viewport_rect().size)
	theme_type_variation = UiScreenTheme.small(UiWindowTheme.CARDS, compact)
	_add_heading(heading, compact)
	return compact


func _add_back(action: Callable, compact: bool) -> void:
	back_button = UiKit.button("CAMPAIGN_BACK", action, UiSounds.BACK)
	back_button.name = "BackButton"
	back_button.theme_type_variation = UiWindowTheme.BACK_BUTTON
	back_button.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	back_button.icon = UiScreenTheme.picture("icon_back")
	back_button.custom_minimum_size = Vector2(BACK_SIZE.x, UiKit.TOUCH_TARGET if compact else BACK_SIZE.y)
	back_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_child(back_button)
	if not compact:
		var version: Label = UiKit.label(MainMenu.version_text(), UiTheme.MENU_VERSION)
		version.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		add_child(version)


func focus_first() -> void:
	for button: Button in buttons:
		if not button.disabled:
			button.grab_focus(true)
			return
	back_button.grab_focus(true)


func close() -> void:
	closed.emit()


func _add_heading(text: String, compact: bool) -> void:
	var heading: Label = UiKit.label(text, UiTheme.MENU_HEADING)
	heading.uppercase = true
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if compact:
		add_child(heading)
		return
	var box: VBoxContainer = VBoxContainer.new()
	box.theme_type_variation = UiScreenTheme.TIGHT_COLUMN
	box.add_child(heading)
	var ornament: TextureRect = UiScreenTheme.image(load(ORNAMENT) as Texture2D, Vector2(SlotCard.SIZE.x, 37))
	box.add_child(ornament)
	add_child(box)


func _choose(slot: int, side: Team.Faction) -> void:
	slot_chosen.emit(slot, side)
