# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Card of one clan when a campaign asks for the player's side (M8-35): its shield, its name and the side
## views of the aircraft the campaign starts with. The clan of a saved campaign is golden, the other steel.
class_name SideCard
extends Button

const SHIELDS: Dictionary[Team.Faction, String] = {Team.Faction.BLUE: "map_shield", Team.Faction.RED: "map_shield_red"}
const FIRST_AIRCRAFT: PackedStringArray = ["scout_t1", "fighter_t1", "bomber_t1"]
const SHIELD_SIZE: Vector2 = Vector2(82, 96)
const VIEW_SIZE: Vector2 = Vector2(104, 52)

var side: Team.Faction

var _least_height: float
var _shield: TextureRect
var _column: VBoxContainer = UiKit.vbox(UiScreenTheme.TIGHT_COLUMN)


func _init(p_side: Team.Faction, is_current: bool, compact: bool) -> void:
	side = p_side
	_least_height = SlotCard.COMPACT_HEIGHT if compact else SlotCard.SIZE.y
	name = "Side%s" % Team.name_of(side).capitalize()
	focus_mode = Control.FOCUS_ALL
	theme_type_variation = UiWindowTheme.CARD if is_current else UiWindowTheme.CARD_EMPTY
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	custom_minimum_size = Vector2(SlotCard.SIZE.x, _least_height)
	pressed.connect(UiSounds.play.bind(UiSounds.CONFIRM))
	_shield = UiScreenTheme.image(UiScreenTheme.picture(SHIELDS[side]), SHIELD_SIZE)
	add_child(_shield)
	_column.alignment = BoxContainer.ALIGNMENT_CENTER
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_column)
	var title: Label = UiKit.label(Team.name_key(side), UiScreenTheme.small(UiWindowTheme.CARD_TITLE, compact))
	title.uppercase = true
	_column.add_child(title)
	var row: HBoxContainer = UiKit.hbox(UiWindowTheme.CARD_ITEM)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_column.add_child(row)
	for type: String in FIRST_AIRCRAFT:
		var aircraft: AircraftDef = load(HomeSide.AIRCRAFT % ("%s_%s" % [Team.name_of(side), type])) as AircraftDef
		var view: Texture2D = load(BriefingScreen.side_view_path(aircraft)) as Texture2D
		row.add_child(UiScreenTheme.image(view, VIEW_SIZE))
	_column.minimum_size_changed.connect(_arrange)
	resized.connect(_arrange)


func _draw() -> void:
	var top: float = size.y * 0.21
	draw_line(Vector2(SlotCard.DIVIDER_X, top), Vector2(SlotCard.DIVIDER_X, size.y - top), SlotCard.DIVIDER, 2.0)


## Large text makes the card taller instead of leaving its frame.
func _arrange() -> void:
	custom_minimum_size.y = maxf(_column.get_combined_minimum_size().y + SlotCard.PADDING, _least_height)
	_shield.position = Vector2(SlotCard.EMBLEM_CENTER_X, size.y * 0.5) - SHIELD_SIZE * 0.5
	_column.position = Vector2(SlotCard.TEXT_X, SlotCard.PADDING * 0.5)
	_column.size = size - Vector2(SlotCard.TEXT_X + SlotCard.TEXT_RIGHT, SlotCard.PADDING)
	queue_redraw()
