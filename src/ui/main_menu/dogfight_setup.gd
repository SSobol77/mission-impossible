# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Dogfight setup of the main menu (M8-20, source_assets/ui/screens/ui_neu_dogfight_design.jpg): side (M9-13),
## map (M8-27), difficulty, enemy fighters and AA guns in framed rows with stepper buttons, usable with touch,
## mouse, keyboard and gamepad.
## `start_requested` carries the scene parameters for `DogfightDirector` (`SceneRouter` key "dogfight").
class_name DogfightSetup
extends InfoPage

signal start_requested(params: Dictionary)

const MAX_AA: int = 6
const CONFIG: String = "res://content/missions/test_flight/dogfight.tres"
const ROW_HEIGHT: float = 96.0
const COMPACT_ROW_HEIGHT: float = 66.0
## Height of the map picture; its width follows from the picture.
const PICTURE_HEIGHT: float = 76.0
const COMPACT_PICTURE_HEIGHT: float = 50.0
## Extra room between the rows and the buttons.
const BUTTON_GAP: float = 6.0
const ICON_WIDTH: float = 68.0
const VALUE_WIDTH: float = 160.0
## Rows that always stay in view on a very low screen; the others scroll.
const MIN_ROWS_HEIGHT: float = 190.0

var maps: Array[SkirmishMapDef] = (load(CONFIG) as DogfightConfig).maps
var side: Team.Faction = Team.Faction.BLUE
var map_index: int = 0
var difficulty: Difficulty.Level = Difficulty.Level.PILOT
var fighters: int = 3
var aa_guns: int = 2

var _side_label: Label
var _map_label: Label
var _map_picture: TextureRect
var _difficulty_label: Label
var _fighters_label: Label
var _aa_label: Label
var _start: DialogButton
var _rows: VBoxContainer
var _rows_scroll: ScrollContainer


func _init() -> void:
	super()
	name = "DogfightSetup"


func focus_start() -> void:
	_start.grab_focus(true)


func params() -> Dictionary:
	return {
		"side": Team.name_of(side),
		"map": String(maps[map_index].id),
		"fighters": fighters,
		"aa_guns": aa_guns,
		"difficulty": int(difficulty),
	}


func _build() -> void:
	_add_title()
	_rows = UiKit.vbox(theme_type_variation)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows_scroll = ScrollContainer.new()
	_rows_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_rows_scroll.follow_focus = true
	_rows_scroll.add_child(_rows)
	add_child(_rows_scroll)
	_side_label = _row("Side", "TEAM_SIDE", "setup_fighter", _step_side)
	_map_label = _row("Map", "DOGFIGHT_MAP", "", _step_map)
	_difficulty_label = _row("Difficulty", "DOGFIGHT_DIFFICULTY", "setup_rank", _step_difficulty)
	_fighters_label = _row("Enemyfighters", "DOGFIGHT_FIGHTERS", "setup_fighter", _step_fighters)
	_aa_label = _row("AAguns", "DOGFIGHT_AA", "setup_gun", _step_aa)
	_add_buttons()
	_refresh()
	var page: ScrollContainer = _page_scroll()
	if page != null and not page.resized.is_connected(_fit_rows):
		page.resized.connect(_fit_rows)
	_fit_rows()
	# Wrapped texts know their height only after the first layout. Not on every layout: a new height starts one.
	get_tree().process_frame.connect(_fit_rows, CONNECT_ONE_SHOT)


## The rows take the height that the page leaves, so the title and the buttons are always in view.
func _fit_rows() -> void:
	if not visible:
		return
	var wanted: float = _rows.get_combined_minimum_size().y
	var others: float = get_combined_minimum_size().y - _rows_scroll.get_combined_minimum_size().y
	var page: ScrollContainer = _page_scroll()
	var free: float = floorf(page.size.y - others) - 1.0 if page != null else wanted
	var height: float = minf(wanted, maxf(free, MIN_ROWS_HEIGHT))
	if not is_equal_approx(height, _rows_scroll.custom_minimum_size.y):
		_rows_scroll.custom_minimum_size.y = height


func _page_scroll() -> ScrollContainer:
	var node: Node = get_parent()
	while node != null and not node is ScrollContainer:
		node = node.get_parent()
	return node as ScrollContainer


func _add_title() -> void:
	_add_header("MENU_DOGFIGHT", "", "setup_wing")
	var heading: HBoxContainer = get_child(0) as HBoxContainer
	var title: Label = heading.get_child(1) as Label
	var is_long: bool = tr(title.text).length() > UiReportTheme.SETUP_TITLE_LETTERS
	var variation: StringName = UiReportTheme.SETUP_TITLE_LONG if is_long else UiReportTheme.SETUP_TITLE
	title.theme_type_variation = UiScreenTheme.small(variation, compact)
	var below: Label = get_child(1) as Label
	remove_child(below)
	below.text = "DOGFIGHT_SUBTITLE"
	below.autowrap_mode = TextServer.AUTOWRAP_OFF
	below.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var line: HBoxContainer = UiKit.hbox(UiDialogTheme.ROW)
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	for side: int in 2:
		var ray: TextureRect = UiScreenTheme.image(UiScreenTheme.picture("setup_line"), Vector2(84, 4))
		ray.flip_h = side == 1
		line.add_child(ray)
	line.add_child(below)
	line.move_child(below, 1)
	var top: VBoxContainer = UiKit.vbox(UiReportTheme.PLATE_TEXT)
	add_child(top)
	heading.reparent(top, false)
	top.add_child(line)


## `node_name` names the stepper buttons (stable for tests).
func _row(node_name: String, caption: String, icon_name: String, step: Callable) -> Label:
	var row: HBoxContainer = UiKit.hbox(UiDialogTheme.ROW)
	if icon_name == "":
		_map_picture = _add_map_picture(row)
	else:
		var picture: TextureRect = _icon(icon_name, UiDialogTheme.PAGE_SCALE * (0.8 if compact else 1.0))
		picture.custom_minimum_size.x = ICON_WIDTH
		row.add_child(picture)
	var text: Label = UiScreenTheme.label(caption, UiScreenTheme.small(UiReportTheme.SETUP_NAME, compact))
	row.add_child(text)
	var stepping: HBoxContainer = UiKit.hbox(UiReportTheme.STEPS)
	var down: SetupStepper = SetupStepper.new(false, step.bind(-1))
	down.name = node_name + "Down"
	stepping.add_child(down)
	var value: Label = UiKit.label("", UiScreenTheme.small(UiReportTheme.SETUP_NUMBER, compact))
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if node_name == "Map":
		value.theme_type_variation = UiScreenTheme.small(UiReportTheme.SETUP_WORD, compact)
		value.custom_minimum_size.x = VALUE_WIDTH
		value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		value.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		stepping.add_child(value)
	elif node_name == "Side":
		value.theme_type_variation = UiScreenTheme.small(UiReportTheme.SETUP_WORD, compact)
		value.custom_minimum_size.x = VALUE_WIDTH
		stepping.add_child(value)
	elif node_name == "Difficulty":
		value.theme_type_variation = UiScreenTheme.small(UiReportTheme.SETUP_WORD, compact)
		var column: VBoxContainer = UiKit.vbox(UiReportTheme.PLATE_TEXT)
		column.alignment = BoxContainer.ALIGNMENT_CENTER
		column.custom_minimum_size.x = VALUE_WIDTH
		column.add_child(_icon("setup_wings", UiDialogTheme.PAGE_SCALE * (0.8 if compact else 1.0)))
		column.add_child(value)
		stepping.add_child(column)
	else:
		var field: PanelContainer = PanelContainer.new()
		field.theme_type_variation = UiReportTheme.SETUP_VALUE
		field.custom_minimum_size = Vector2(VALUE_WIDTH, 70)
		field.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		field.add_child(value)
		stepping.add_child(field)
	var up: SetupStepper = SetupStepper.new(true, step.bind(1))
	up.name = node_name + "Up"
	stepping.add_child(up)
	row.add_child(stepping)
	var panel: PanelContainer = _panel(UiReportTheme.SETUP_ROW, row)
	panel.custom_minimum_size.y = COMPACT_ROW_HEIGHT if compact else ROW_HEIGHT
	_rows.add_child(panel)
	return value


func _add_map_picture(row: HBoxContainer) -> TextureRect:
	var size: Vector2 = maps[0].picture.get_size()
	var height: float = COMPACT_PICTURE_HEIGHT if compact else PICTURE_HEIGHT
	var picture: TextureRect = UiScreenTheme.image(maps[0].picture, Vector2(size.x / size.y, 1.0) * height)
	row.add_child(picture)
	return picture


func _add_buttons() -> void:
	_add_footer(0.0)
	# A low screen gives the room of the version line to the rows.
	(get_child(-1) as Control).visible = not compact
	var gap: Control = Control.new()
	gap.custom_minimum_size.y = 0.0 if compact else BUTTON_GAP
	add_child(gap)
	move_child(gap, back_button.get_index())
	var actions: HBoxContainer = UiKit.hbox(UiTheme.WIDE_ROW)
	add_child(actions)
	move_child(actions, back_button.get_index())
	back_button.reparent(actions, false)
	_start = DialogButton.make(
		"DOGFIGHT_START",
		func() -> void: start_requested.emit(params()),
		UiSounds.CONFIRM,
		UiDialogTheme.GOLD_ROW,
		"chevrons_right",
		"take_off"
	)
	_start.name = "Start"
	_start.custom_minimum_size.y = back_button.custom_minimum_size.y
	actions.add_child(_start)
	for button: Button in [back_button, _start]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL


## Two sides: both steppers switch.
func _step_side(_direction: int) -> void:
	side = Team.opponent(side)
	_refresh()


func _step_map(direction: int) -> void:
	map_index = wrapi(map_index + direction, 0, maps.size())
	_refresh()


func _step_difficulty(direction: int) -> void:
	difficulty = (clampi(difficulty + direction, Difficulty.Level.RECRUIT, Difficulty.Level.ACE) as Difficulty.Level)
	_refresh()


func _step_fighters(direction: int) -> void:
	fighters = clampi(fighters + direction, 1, DogfightConfig.MAX_FIGHTERS)
	_refresh()


func _step_aa(direction: int) -> void:
	aa_guns = clampi(aa_guns + direction, 0, MAX_AA)
	_refresh()


func _refresh() -> void:
	_side_label.text = Team.name_key(side)
	_map_label.text = maps[map_index].name_key
	_map_picture.texture = maps[map_index].picture
	_difficulty_label.text = tr("DIFFICULTY_" + Difficulty.name_of(difficulty))
	_fighters_label.text = str(fighters)
	_aa_label.text = str(aa_guns)
