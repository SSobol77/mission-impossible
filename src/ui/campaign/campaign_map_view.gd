# SPDX-License-Identifier: GPL-2.0-only
## Drawing of the campaign map (M5-04, UI-SCR-CAMPAIGN in docs/assets/14-ui.md): a stylised paper
## map with the 12 sectors coloured by owner, the front line, prerequisite links and one button per
## mission node. Map space (0..1, north up) is fitted into the control with MAP_ASPECT kept.
## Sectors listed in `flipping` blend from Red to Blue while `flip_progress` runs 0 -> 1, and the
## front line cross-fades from the old border to the new one.
class_name CampaignMapView
extends Control

## A node gained focus (keyboard/gamepad) or was pressed.
signal node_selected(id: StringName)
## A node was pressed (tap, click, Enter, gamepad A).
signal node_activated(id: StringName)

## Width / height of the drawn map.
const MAP_ASPECT: float = 1.6
const PAPER: Color = Color(0.851, 0.804, 0.69)
const PAPER_EDGE: Color = Color(0.42, 0.36, 0.27)
const LINK: Color = Color(0.2, 0.17, 0.13, 0.55)
const FRONT: Color = Color(0.949, 0.761, 0.188)
const SECTOR_FILL_ALPHA: float = 0.55
const FRONT_WIDTH: float = 7.0
const NODE_SIZE: Vector2 = Vector2(112, UiKit.TOUCH_TARGET)

var campaign: CampaignDef
var state: CampaignState = CampaignState.new()
## Sector ids turned Blue by the last mission (animated once).
var flipping: Array[StringName] = []
var flip_progress: float = 1.0:
	set(value):
		flip_progress = clampf(value, 0.0, 1.0)
		queue_redraw()
## Mission id -> its node button.
var buttons: Dictionary[StringName, Button] = {}

var _owners_now: Dictionary = {}
var _owners_before: Dictionary = {}
var _front_now: Array[PackedVector2Array] = []
var _front_before: Array[PackedVector2Array] = []


func _ready() -> void:
	resized.connect(_place_buttons)


## Sets the campaign and progress; rebuilds the node buttons.
func setup(p_campaign: CampaignDef, p_state: CampaignState, p_flipping: Array[StringName] = []) -> void:
	campaign = p_campaign
	state = p_state
	flipping = p_flipping.duplicate()
	_owners_now = campaign.owners(state)
	_owners_before = _owners_now.duplicate()
	for id: StringName in flipping:
		_owners_before[id] = CampaignDef.RED
	_front_now = campaign.front_edges(_owners_now)
	_front_before = campaign.front_edges(_owners_before)
	flip_progress = 0.0 if not flipping.is_empty() else 1.0
	_build_buttons()
	_place_buttons()
	queue_redraw()


## Largest rect with MAP_ASPECT that fits `view`, centred.
static func fit_rect(view: Vector2) -> Rect2:
	var width: float = minf(view.x, view.y * MAP_ASPECT)
	var map_size: Vector2 = Vector2(width, width / MAP_ASPECT)
	return Rect2((view - map_size) * 0.5, map_size)


func map_rect() -> Rect2:
	return fit_rect(size)


func to_view(point: Vector2) -> Vector2:
	var rect: Rect2 = map_rect()
	return rect.position + point * rect.size


func owner_colour(sector_id: StringName) -> Color:
	var owner_now: String = _owners_now.get(sector_id, CampaignDef.RED)
	var now: Color = _team_colour(owner_now)
	if not flipping.has(sector_id):
		return now
	var owner_before: String = _owners_before.get(sector_id, CampaignDef.RED)
	return _team_colour(owner_before).lerp(now, flip_progress)


static func _team_colour(owner: String) -> Color:
	if owner == CampaignDef.BLUE:
		return Accessibility.pick(UiTheme.ALLY, Accessibility.Role.BLUE)
	return Accessibility.pick(UiTheme.ENEMY, Accessibility.Role.RED)


func _build_buttons() -> void:
	for button: Button in buttons.values():
		button.queue_free()
	buttons.clear()
	for node: CampaignMissionDef in campaign.missions:
		var button: Button = Button.new()
		button.name = "Node_%s" % node.id
		button.custom_minimum_size = NODE_SIZE
		button.size = NODE_SIZE
		button.text = String(node.id).to_upper()
		button.expand_icon = false
		button.theme_type_variation = UiTheme.MAP_NODE
		var status: CampaignDef.Status = campaign.status(node.id, state)
		if status == CampaignDef.Status.LOCKED:
			button.icon = IconSet.texture(&"icon_lock")
		elif status == CampaignDef.Status.COMPLETED:
			button.icon = IconSet.texture(&"icon_star_full")
		button.pressed.connect(UiSounds.play.bind(UiSounds.TAP))
		button.pressed.connect(_on_node_pressed.bind(node.id))
		button.focus_entered.connect(_on_node_focused.bind(node.id))
		add_child(button)
		buttons[node.id] = button


func _place_buttons() -> void:
	if campaign == null:
		return
	for node: CampaignMissionDef in campaign.missions:
		var button: Button = buttons.get(node.id)
		if button != null:
			button.size = NODE_SIZE
			button.position = (to_view(node.position) - NODE_SIZE * 0.5).round()
	queue_redraw()


func _on_node_pressed(id: StringName) -> void:
	node_selected.emit(id)
	node_activated.emit(id)


func _on_node_focused(id: StringName) -> void:
	node_selected.emit(id)


func _draw() -> void:
	if campaign == null:
		return
	var rect: Rect2 = map_rect()
	draw_rect(rect, PAPER)
	for sector: CampaignSectorDef in campaign.sectors:
		var points: PackedVector2Array = PackedVector2Array()
		for point: Vector2 in sector.polygon:
			points.append(to_view(point))
		var fill: Color = owner_colour(sector.id)
		fill.a = SECTOR_FILL_ALPHA
		draw_colored_polygon(points, fill)
		var outline: PackedVector2Array = points.duplicate()
		outline.append(points[0])
		draw_polyline(outline, PAPER_EDGE, 2.0, true)
	_draw_front(_front_before, 1.0 - flip_progress)
	_draw_front(_front_now, flip_progress)
	_draw_links()
	_draw_sector_names()
	draw_rect(rect, PAPER_EDGE, false, 3.0)


func _draw_front(edges: Array[PackedVector2Array], alpha: float) -> void:
	if alpha <= 0.0:
		return
	var colour: Color = FRONT
	colour.a = alpha
	for edge: PackedVector2Array in edges:
		draw_line(to_view(edge[0]), to_view(edge[1]), colour, FRONT_WIDTH, true)


## Dashed prerequisite links from each required mission to the mission that needs it.
func _draw_links() -> void:
	for node: CampaignMissionDef in campaign.missions:
		for required: StringName in node.requires:
			var from: CampaignMissionDef = campaign.mission(required)
			if from != null:
				draw_dashed_line(to_view(from.position), to_view(node.position), LINK, 3.0, 12.0, true, true)


func _draw_sector_names() -> void:
	var font: Font = get_theme_default_font()
	var font_size: int = 18
	for sector: CampaignSectorDef in campaign.sectors:
		var text: String = tr(sector.name_key)
		var at: Vector2 = to_view(sector.centre()) - Vector2(0, NODE_SIZE.y * 0.5 + 14.0)
		var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		draw_string(font, at - Vector2(width * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, PAPER_EDGE)
