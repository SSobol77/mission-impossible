# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Drawing of the campaign map (M5-04, UI-SCR-CAMPAIGN in docs/assets/14-ui.md): the framed
## map of the owner's design (M8-14) with the 12 sectors coloured by owner under a relief picture, the
## hatched front line, prerequisite links and one button per mission node. Map space
## (0..1, north up) is fitted into the control (`fit_rect`).
## Sectors listed in `flipping` blend from Red to Blue while `flip_progress` runs 0 -> 1, and the
## front line cross-fades from the old border to the new one.
class_name CampaignMapView
extends Control

## A node gained focus (keyboard/gamepad) or was pressed.
signal node_selected(id: StringName)
## A node was pressed (tap, click, Enter, gamepad A).
signal node_activated(id: StringName)

## Width / height of the drawn map. Beside the panel of a small phone it may be as tall as MIN_ASPECT, so that
## the mission nodes keep their touch size without covering each other.
const MAP_ASPECT: float = 1.6
const MIN_ASPECT: float = 1.3
## Sector colours under the relief (`map_terrain`), which darkens and lightens them.
const BLUE_LAND: Color = Color(0.275, 0.392, 0.49)
const RED_LAND: Color = Color(0.514, 0.275, 0.216)
const BORDER: Color = Color(0.08, 0.06, 0.05, 0.4)
const LINK: Color = Color(0.95, 0.9, 0.8, 0.85)
const NAME: Color = Color(0.93, 0.91, 0.85, 0.95)
const FRONT: Color = Color(1.0, 0.8, 0.36)
const FRONT_WIDTH: float = 5.0
## Half width of the hatched band along the front line and the distance of its strokes, in units on a map
## 1580 units wide.
const HATCH_REACH: float = 24.0
const HATCH_STEP: float = 9.0
const DESIGN_WIDTH: float = 1580.0
## Places of the frame and the relief in map space, rims included (tools/gen_screen_art.py).
const FRAME: Rect2 = Rect2(-0.0078, -0.0156, 1.0126, 1.035)
const TERRAIN: Rect2 = Rect2(0.0408, 0.0586, 0.9204, 0.8822)
## The eagle shield stands in the Blue home sectors, between the nodes.
const SHIELDS: Dictionary[StringName, Vector2] = {
	&"sector_h1": Vector2(0.2126, 0.25),
	&"sector_h3": Vector2(0.098, 0.846),
}
const SHIELD_SIZE: Vector2 = Vector2(83, 97)
const LOCKED_TINT: Color = Color(0.88, 0.88, 0.88, 1.0)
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

var _terrain: Texture2D = UiScreenTheme.picture("map_terrain")
var _frame: Texture2D = UiScreenTheme.picture("map_frame")
var _shield: Texture2D = UiScreenTheme.picture("map_shield_red" if HomeSide.side == Team.Faction.RED else "map_shield")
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


## Largest rect between MIN_ASPECT and MAP_ASPECT that fits `view`, centred.
static func fit_rect(view: Vector2) -> Rect2:
	var width: float = minf(view.x, view.y * MAP_ASPECT)
	var map_size: Vector2 = Vector2(width, minf(view.y, width / MIN_ASPECT))
	return Rect2((view - map_size) * 0.5, map_size)


func map_rect() -> Rect2:
	return fit_rect(size)


## The map with its frame.
func frame_rect() -> Rect2:
	var rect: Rect2 = map_rect()
	return Rect2(rect.position + FRAME.position * rect.size, FRAME.size * rect.size)


## Marks the node of the mission shown in the panel.
func show_selected(id: StringName) -> void:
	for node_id: StringName in buttons:
		buttons[node_id].set_pressed_no_signal(node_id == id)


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
	if (owner == CampaignDef.BLUE) == (HomeSide.side == Team.Faction.BLUE):
		return Accessibility.pick(BLUE_LAND, Accessibility.Role.BLUE)
	return Accessibility.pick(RED_LAND, Accessibility.Role.RED)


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
		button.toggle_mode = true
		var status: CampaignDef.Status = campaign.status(node.id, state)
		button.icon = UiScreenTheme.picture("icon_star" if status == CampaignDef.Status.COMPLETED else "icon_target")
		if status == CampaignDef.Status.LOCKED:
			button.modulate = LOCKED_TINT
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
	for sector: CampaignSectorDef in campaign.sectors:
		var points: PackedVector2Array = PackedVector2Array()
		for point: Vector2 in sector.polygon:
			points.append(to_view(point))
		draw_colored_polygon(points, owner_colour(sector.id))
		points.append(points[0])
		draw_polyline(points, BORDER, 1.5, true)
	draw_texture_rect(_terrain, Rect2(rect.position + TERRAIN.position * rect.size, TERRAIN.size * rect.size), false)
	_draw_front(_front_before, 1.0 - flip_progress)
	_draw_front(_front_now, flip_progress)
	draw_texture_rect(_frame, frame_rect(), false)
	_draw_shields()
	_draw_links()
	_draw_sector_names()


## Golden line with a glow and hatched bands on both sides.
func _draw_front(edges: Array[PackedVector2Array], alpha: float) -> void:
	if alpha <= 0.0:
		return
	var scale: float = map_rect().size.x / DESIGN_WIDTH
	var reach: float = HATCH_REACH * scale
	var strokes: PackedVector2Array = PackedVector2Array()
	for edge: PackedVector2Array in edges:
		var from: Vector2 = to_view(edge[0])
		var to: Vector2 = to_view(edge[1])
		var along: Vector2 = (to - from).normalized()
		var across: Vector2 = along.orthogonal() * reach
		draw_colored_polygon(
			PackedVector2Array([from - across, to - across, to + across, from + across]), Color(FRONT, 0.16 * alpha)
		)
		var count: int = floori(from.distance_to(to) / (HATCH_STEP * scale))
		for i: int in count:
			var middle: Vector2 = from + along * (HATCH_STEP * scale * (i + 0.5))
			strokes.append(middle - across - along * reach)
			strokes.append(middle + across + along * reach)
	if not strokes.is_empty():
		draw_multiline(strokes, Color(FRONT, 0.4 * alpha), 1.5 * scale)
	for width: float in [FRONT_WIDTH * 2.6, FRONT_WIDTH]:
		var colour: Color = Color(FRONT, alpha * (1.0 if width == FRONT_WIDTH else 0.22))
		for edge: PackedVector2Array in edges:
			draw_line(to_view(edge[0]), to_view(edge[1]), colour, width * scale, true)
			draw_circle(to_view(edge[1]), width * scale * 0.5, colour, true, -1.0, true)


func _draw_shields() -> void:
	var box: Vector2 = SHIELD_SIZE * map_rect().size.x / DESIGN_WIDTH
	for id: StringName in SHIELDS:
		if _owners_now.get(id, CampaignDef.RED) == CampaignDef.BLUE:
			draw_texture_rect(_shield, Rect2(to_view(SHIELDS[id]) - box * 0.5, box), false)


## Dashed prerequisite links from each required mission to the mission that needs it.
func _draw_links() -> void:
	for node: CampaignMissionDef in campaign.missions:
		for required: StringName in node.requires:
			var from: CampaignMissionDef = campaign.mission(required)
			if from != null:
				draw_dashed_line(to_view(from.position), to_view(node.position), LINK, 3.0, 12.0, true, true)


func _draw_sector_names() -> void:
	var font: Font = get_theme_font(&"font", UiScreenTheme.NOTE)
	var taken: Array[Rect2] = []
	for button: Button in buttons.values():
		taken.append(Rect2(button.position, NODE_SIZE))
	var font_size: int = clampi(roundi(20.0 * map_rect().size.x / DESIGN_WIDTH), 15, 20)
	for sector: CampaignSectorDef in campaign.sectors:
		var text: String = tr(sector.name_key)
		var box: Vector2 = Vector2(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x, font_size)
		var at: Vector2 = _free_place(to_view(sector.centre()) - Vector2(0, NODE_SIZE.y * 0.5 + 14.0), box, taken)
		# On a phone the nodes can leave no room for a name; a covered one would only be noise.
		if at == Vector2.INF:
			continue
		taken.append(Rect2(at - Vector2(0, box.y), box))
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5, Color(0, 0, 0, 0.4))
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, NAME)


## Baseline start of a name of `box` size near `centre` (middle of the baseline) clear of the `taken` places;
## `Vector2.INF` when there is none.
func _free_place(centre: Vector2, box: Vector2, taken: Array[Rect2]) -> Vector2:
	var start: Vector2 = centre - Vector2(box.x * 0.5, 0.0)
	var land: Rect2 = Rect2(map_rect().position + TERRAIN.position * map_rect().size, TERRAIN.size * map_rect().size)
	for distance: float in [0.0, 20.0, 40.0, 60.0, 80.0, 100.0, 120.0]:
		for step: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN, Vector2.UP]:
			var at: Vector2 = start + step * distance
			var area: Rect2 = Rect2(at - Vector2(0, box.y), box).grow(3.0)
			var covered: bool = taken.any(func(other: Rect2) -> bool: return other.intersects(area))
			if land.encloses(area) and not covered:
				return at
	return Vector2.INF
