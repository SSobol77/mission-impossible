# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Card of one save slot (M8-15, source_assets/ui/screens/ui_neu_slots_design.jpg): golden with emblem,
## campaign numbers and progress for a saved campaign, steel with a plus sign for an empty or unreadable slot.
class_name SlotCard
extends Button

## Card, emblem and divider of the picture in viewport units.
const SIZE: Vector2 = Vector2(571, 167)
const COMPACT_HEIGHT: float = 126.0
const EMBLEM: float = 82.0
const EMBLEM_CENTER_X: float = 63.0
const DIVIDER_X: float = 116.0
const TEXT_X: float = 138.0
const TEXT_RIGHT: float = 24.0
const PADDING: float = 24.0
const DIVIDER: Color = Color(0.6, 0.68, 0.72, 0.6)
const DIVIDER_GOLD: Color = Color(0.86, 0.7, 0.4, 0.7)

var info: SlotPicker.SlotInfo

var _compact: bool = false
var _column: VBoxContainer
var _emblem: TextureRect


func _init(slot: int, p_info: SlotPicker.SlotInfo, compact: bool) -> void:
	info = p_info
	_compact = compact
	name = "Slot%d" % slot
	disabled = not info.is_readable
	focus_mode = Control.FOCUS_ALL
	theme_type_variation = UiWindowTheme.CARD if info.has_campaign() else UiWindowTheme.CARD_EMPTY
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	custom_minimum_size = Vector2(SIZE.x, COMPACT_HEIGHT if compact else SIZE.y)
	pressed.connect(UiSounds.play.bind(UiSounds.CONFIRM))
	_emblem = UiScreenTheme.image(
		UiScreenTheme.picture("icon_slot_emblem" if info.has_campaign() else "icon_slot_empty"), Vector2.ZERO
	)
	add_child(_emblem)
	_column = VBoxContainer.new()
	_column.theme_type_variation = UiScreenTheme.TIGHT_COLUMN
	_column.alignment = BoxContainer.ALIGNMENT_CENTER
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_column)
	var title: Label = _label(tr("SLOT_TITLE") % slot, UiWindowTheme.CARD_TITLE)
	title.uppercase = true
	if info.has_campaign():
		title.text = "%s · %s" % [title.text, tr(Team.name_key(info.side))]
	_column.add_child(title)
	if info.has_campaign():
		_add_campaign()
	else:
		var note: Label = _label(info.text, UiWindowTheme.CARD_DIM if info.is_readable else UiWindowTheme.CODE_WRONG)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_column.add_child(note)
		if not compact:
			_column.add_child(HSeparator.new())
	_column.minimum_size_changed.connect(_arrange)
	resized.connect(_arrange)


## Every text on the card, for tests and screen readers.
func summary() -> String:
	var texts: PackedStringArray = []
	for node: Node in _column.find_children("*", "Label", true, false):
		texts.append((node as Label).text)
	return " ".join(texts)


func _draw() -> void:
	var top: float = size.y * 0.21
	var color: Color = DIVIDER_GOLD if info.has_campaign() else DIVIDER
	draw_line(Vector2(DIVIDER_X, top), Vector2(DIVIDER_X, size.y - top), color, 2.0)


func _add_campaign() -> void:
	var row: HFlowContainer = HFlowContainer.new()
	row.theme_type_variation = UiWindowTheme.CARD_ROW
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_column.add_child(row)
	row.add_child(_label(tr("SLOT_MISSIONS") % [info.missions, info.mission_count], UiWindowTheme.CARD_TEXT))
	_add_number(row, "icon_slot_medal", tr("SLOT_CREDITS") % info.credits)
	_add_number(row, "icon_slot_sectors", tr("SLOT_SECTORS") % info.sectors)
	var line: HBoxContainer = HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_column.add_child(line)
	var bar: ProgressBar = ProgressBar.new()
	bar.theme_type_variation = UiWindowTheme.CARD_BAR
	bar.show_percentage = false
	bar.max_value = maxi(info.mission_count, 1)
	bar.value = info.missions
	bar.custom_minimum_size = Vector2(0, 11)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(bar)
	var action: Label = _label("SLOT_LOAD", UiWindowTheme.CARD_ACTION)
	action.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_INHERIT
	action.uppercase = true
	line.add_child(action)


## Pictogram and number stay together when the row wraps.
func _add_number(row: HFlowContainer, art: String, text: String) -> void:
	var item: HBoxContainer = HBoxContainer.new()
	item.theme_type_variation = UiWindowTheme.CARD_ITEM
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(item)
	item.add_child(_label("·", UiWindowTheme.CARD_TEXT))
	var side: float = 22.0 if _compact else 25.0
	item.add_child(UiScreenTheme.image(UiScreenTheme.picture(art), Vector2(side, side)))
	item.add_child(_label(text, UiWindowTheme.CARD_TEXT))


func _label(text: String, variation: StringName) -> Label:
	var label: Label = UiKit.label(text, UiScreenTheme.small(variation, _compact))
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	return label


func _arrange() -> void:
	# Large text makes the card taller instead of leaving its frame.
	var wanted: float = _column.get_combined_minimum_size().y + PADDING
	custom_minimum_size.y = maxf(wanted, COMPACT_HEIGHT if _compact else SIZE.y)
	_emblem.size = Vector2(EMBLEM, EMBLEM)
	var center_y: float = size.y * (0.41 if info.has_campaign() and not _compact else 0.5)
	_emblem.position = Vector2(EMBLEM_CENTER_X, center_y) - _emblem.size * 0.5
	_column.position = Vector2(TEXT_X, PADDING * 0.5)
	_column.size = Vector2(size.x - TEXT_X - TEXT_RIGHT, size.y - PADDING)
	queue_redraw()
