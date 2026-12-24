# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## UI-HUD-OBJ (M3-12, docs/assets/14-ui.md §4): objective tracker, top-left, at most `MAX_LINES`
## lines. Each line: objective icon + "state, role, title, progress" text on a strip of dark glass (M8-19). Active
## objectives in Objective yellow, completed ones get a yellow tick, failed ones are dimmed red.
## Rows are reused (no node churn when progress changes). A new or finished objective unrolls from the left.
## A long text takes the largest of the `VARIATIONS` that keeps the strip inside `max_width`.
class_name HudObjectiveTracker
extends VBoxContainer

const MAX_LINES: int = 3
const ICON_SIZE: Vector2 = Vector2(38, 38)
const VARIATIONS: Array[StringName] = [UiFlightTheme.LINE, UiFlightTheme.LINE_SMALL, UiFlightTheme.LINE_TINY]
## On a phone (M8-26).
const PHONE_VARIATIONS: Array[StringName] = [UiFlightTheme.PHONE_LINE, UiFlightTheme.PHONE_LINE_SMALL]
const PHONE_ICON: Vector2 = Vector2(28, 28)
## On a glass panel (M8-21): smaller texts, icons and gaps, and the panel's margins around the lines.
const GLASS_VARIATIONS: Array[StringName] = [UiFlightTheme.PILOT_LINE, UiFlightTheme.PILOT_LINE_SMALL]
const GLASS_ICON: Vector2 = Vector2(28, 28)
const GLASS_STAR: Vector2 = Vector2(22, 22)
const GLASS_PAD: Vector2 = Vector2(20.0, 12.0)
const BULLET: String = "•"
const SLIDE_S: float = 0.35
const FAILED_TINT: Color = Color(1.0, 0.353, 0.278, 0.75)


## One objective as the tracker shows it.
class Entry:
	extends RefCounted
	var id: StringName
	var objective: ObjectiveDef
	var state: ObjectiveDef.State
	var text: String

	func _init(p_objective: ObjectiveDef, p_state: ObjectiveDef.State, p_text: String) -> void:
		id = p_objective.id
		objective = p_objective
		state = p_state
		text = p_text


## Widest row, viewport units (0 = no limit); set by the HUD layout.
var max_width: float = 0.0:
	set(value):
		if is_equal_approx(value, max_width):
			return
		max_width = value
		for row: HBoxContainer in _rows:
			_fit(row)

## Smaller texts and icons for phones.
var small: bool = false:
	set(value):
		small = value
		for row: HBoxContainer in _rows:
			(row.get_child(0) as Control).custom_minimum_size = _icon_size()
			_fit(row)
## Lines on one glass panel that hangs from the top edge of the screen, `bleed` units above the tracker.
var glass: bool = false:
	set(value):
		if value == glass:
			return
		glass = value
		_dress()
var bleed: float = 0.0:
	set(value):
		bleed = value
		queue_redraw()

var _rows: Array[HBoxContainer] = []
var _shown: Array[StringName] = []
## State of each shown objective, to notice what is new.
var _states: Dictionary[StringName, ObjectiveDef.State] = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme_type_variation = UiFlightTheme.LINES
	for i: int in MAX_LINES:
		var row: HBoxContainer = HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var icon: TextureRect = TextureRect.new()
		icon.custom_minimum_size = ICON_SIZE
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(icon)
		var bullet: Label = Label.new()
		bullet.theme_type_variation = UiFlightTheme.PILOT_LINE
		bullet.text = BULLET
		row.add_child(bullet)
		var star: TextureRect = TextureRect.new()
		star.texture = UiFlightTheme.picture("star")
		star.custom_minimum_size = GLASS_STAR
		star.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		star.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(star)
		var strip: PanelContainer = PanelContainer.new()
		strip.theme_type_variation = UiFlightTheme.STRIP
		strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(strip)
		var label: Label = Label.new()
		label.theme_type_variation = UiFlightTheme.LINE
		strip.add_child(label)
		row.visible = false
		add_child(row)
		_rows.append(row)
	sort_children.connect(queue_redraw)
	_dress()


## Shows the most relevant `MAX_LINES` entries (see `select`); returns their ids in display order.
func show_entries(entries: Array[Entry]) -> Array[StringName]:
	var picked: Array[Entry] = select(entries)
	_shown.clear()
	var before: Dictionary[StringName, ObjectiveDef.State] = _states
	_states = {}
	for i: int in _rows.size():
		var row: HBoxContainer = _rows[i]
		row.visible = i < picked.size()
		if not row.visible:
			continue
		var entry: Entry = picked[i]
		_shown.append(entry.id)
		var icon: TextureRect = row.get_child(0)
		var label: Label = _label_of(row)
		icon.texture = IconSet.objective_icon(entry.objective)
		var bonus: bool = entry.objective.role == ObjectiveDef.Role.BONUS
		(row.get_child(2) as Control).visible = glass and bonus
		var text: String = glass_text(entry.text) if glass else entry.text
		if label.text != text:
			label.text = text
			_fit(row)
		_states[entry.id] = entry.state
		if not before.is_empty() and before.get(entry.id, -1) != entry.state:
			_slide_in(row)
		match entry.state:
			ObjectiveDef.State.COMPLETED:
				row.modulate = UiTheme.OBJECTIVE
				icon.modulate = Color.WHITE
			ObjectiveDef.State.FAILED:
				row.modulate = FAILED_TINT
				icon.modulate = Color.WHITE
			_:
				row.modulate = Color.WHITE
				icon.modulate = UiTheme.OBJECTIVE
	return _shown.duplicate()


static func _label_of(row: HBoxContainer) -> Label:
	return row.get_child(3).get_child(0) as Label


## Text of a line on the glass panel: the bullet and the star stand before it as parts of their own, and the count
## follows a colon ("Photograph the fords: 0 / 4").
static func glass_text(text: String) -> String:
	var line: String = text
	for sign_text: String in ["▸ ", "· ", "★ "]:
		line = line.trim_prefix(sign_text)
	var count: RegExMatch = RegEx.create_from_string("^(.*\\S)  (\\d+)/(\\d+)$").search(line)
	return "%s: %s / %s" % [count.get_string(1), count.get_string(2), count.get_string(3)] if count != null else line


## Look of the rows: strips beside the flight controls, or bare lines on one glass panel.
func _dress() -> void:
	for row: HBoxContainer in _rows:
		(row.get_child(0) as Control).custom_minimum_size = _icon_size()
		(row.get_child(1) as Control).visible = glass
		(row.get_child(2) as Control).visible = false
		(row.get_child(3) as Control).theme_type_variation = UiFlightTheme.BARE if glass else UiFlightTheme.STRIP
		_label_of(row).text = ""
	theme_type_variation = UiFlightTheme.GLASS_LINES if glass else UiFlightTheme.LINES
	queue_redraw()


## Panel around the shown lines, own coordinates.
func panel_rect() -> Rect2:
	var width: float = 0.0
	var foot: float = 0.0
	for row: HBoxContainer in _rows:
		if row.visible:
			width = maxf(width, row.get_combined_minimum_size().x)
			foot = row.position.y + row.size.y
	return Rect2(-GLASS_PAD.x, -bleed, width + GLASS_PAD.x * 2.0, foot + bleed + GLASS_PAD.y)


func _draw() -> void:
	if not glass or not _rows[0].visible:
		return
	var panel: Rect2 = panel_rect()
	draw_style_box(get_theme_stylebox(&"panel", UiFlightTheme.GLASS_TOP), panel)
	for i: int in range(1, _rows.size()):
		if _rows[i].visible:
			var y: float = _rows[i].position.y - UiFlightTheme.GLASS_GAP * 0.5
			draw_line(
				Vector2(0.0, y), Vector2(panel.size.x - GLASS_PAD.x * 2.0, y), Color(UiFlightTheme.WHITE, 0.28), 2.0
			)


func _variations() -> Array[StringName]:
	if glass:
		return GLASS_VARIATIONS
	return PHONE_VARIATIONS if small else VARIATIONS


func _icon_size() -> Vector2:
	if glass:
		return GLASS_ICON
	return PHONE_ICON if small else ICON_SIZE


func _fit(row: HBoxContainer) -> void:
	var label: Label = _label_of(row)
	for variation: StringName in _variations():
		label.theme_type_variation = variation
		if max_width <= 0.0 or row.get_combined_minimum_size().x <= max_width:
			return


## The strip moves inside its row, so the container keeps its place.
func _slide_in(row: HBoxContainer) -> void:
	if not is_inside_tree():
		return
	var strip: Control = row.get_child(3)
	strip.pivot_offset = Vector2.ZERO
	strip.modulate = Color(1.8, 1.7, 1.3, 0.2)
	var tween: Tween = strip.create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(strip, ^"modulate", Color.WHITE, SLIDE_S)
	tween.parallel().tween_property(strip, ^"scale:x", 1.0, SLIDE_S).from(0.75)


## Canvas rectangle of the shown lines: icon and text, not the full width of the tracker.
func text_rect() -> Rect2:
	if glass:
		var panel: Rect2 = panel_rect()
		return Rect2(global_position + panel.position, panel.size)
	var rect: Rect2 = Rect2(global_position, Vector2.ZERO)
	for row: HBoxContainer in _rows:
		if row.visible:
			rect = rect.merge(Rect2(row.global_position, row.get_combined_minimum_size()))
	return rect


func shown_ids() -> Array[StringName]:
	return _shown.duplicate()


## Display order: active before finished, then primary, secondary, bonus; mission order last.
## At most `MAX_LINES` entries.
static func select(entries: Array[Entry]) -> Array[Entry]:
	var order: Array[int] = []
	for i: int in entries.size():
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool: return _rank(entries[a], a) < _rank(entries[b], b))
	var out: Array[Entry] = []
	for i: int in order.slice(0, MAX_LINES):
		out.append(entries[i])
	return out


static func _rank(entry: Entry, index: int) -> int:
	var finished: int = 0 if entry.state == ObjectiveDef.State.ACTIVE else 1
	return finished * 10000 + int(entry.objective.role) * 100 + index
