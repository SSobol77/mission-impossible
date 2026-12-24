# SPDX-License-Identifier: GPL-2.0-only
## Campaign map screen (M5-04, UI-SCR-CAMPAIGN, docs/06-controls-ux.md §3): act header, credits,
## the sector map with mission nodes (CampaignMapView) and a panel for the selected mission with
## Fly and Back. Mission availability comes from `CampaignDef` prerequisites. Wide screens (phones)
## put the panel beside the map, tall ones (tablets) below it.
## Session: `SceneRouter.current_params[CampaignService.PARAM]`, else the last played save slot
## (`general/last_slot`, slot 1 when none) is opened.
## After the first completion of an act's finale the act-complete screen (ActCompletePanel) opens over
## the map once, listing the aircraft the finale unlocked. After the last act (M20) its button leads
## to the campaign end sequence and credits (CreditsScreen, M7-05).
## Cinematics (M7-11, CinematicSchedule): the map opens the cinematic screen for the intro and the
## current act's intro once; closing the act-complete screen plays the act outro (and the finale
## before the credits). "Cinematics" replays the ones seen. `play_cinematics` is off in headless runs
## (tests and probes), which keeps the M5 flow unchanged there.
class_name CampaignMap
extends Control

## Emitted before every scene change (tests and probes follow the flow through it).
signal navigation_requested(path: String)

const PATH: String = "res://src/ui/campaign/campaign_map.tscn"
const CAMPAIGN: String = "res://content/campaign/blue_campaign.tres"
const BRIEFING: String = "res://src/ui/mission/briefing.tscn"
const MAIN_MENU: String = "res://src/ui/main_menu/main_menu.tscn"
## Campaign end sequence (M7-05), after the act-complete screen of the last act.
const CREDITS: String = "res://src/ui/campaign/credits.tscn"
const CINEMATIC: String = "res://src/ui/cinematic/cinematic_screen.tscn"
const DEFAULT_SLOT: int = 1
## Screens narrower than this width / height ratio stack the panel under the map.
const STACK_BELOW_ASPECT: float = 1.6
const PANEL_WIDTH: float = 432.0
const PANEL_HEIGHT: float = 420.0
## The panel follows the height of the map frame, but never gets lower than this.
const PANEL_MIN_HEIGHT: float = 780.0
## The act title is set in two lines, split after this dash ("Act I — Border Skies").
const TITLE_DASH: String = "—"
const STATUS_COLORS: Array[Color] = [Color(0.55, 0.6, 0.62), Color(0.45, 0.8, 0.36), Color(1.0, 0.79, 0.35)]
const FLIP_TIME_S: float = 1.4
const STATUS_KEYS: PackedStringArray = [
	"CAMPAIGN_STATUS_LOCKED", "CAMPAIGN_STATUS_AVAILABLE", "CAMPAIGN_STATUS_COMPLETED"
]

## False in tests: scene changes are only reported via `navigation_requested`.
var navigate: bool = true
## Plays scheduled cinematics (off headless; tests set it).
var play_cinematics: bool = DisplayServer.get_name() != "headless"
var campaign: CampaignDef
var session: CampaignService
var state: CampaignState
var selected: StringName = &""
var view: CampaignMapView
var fly_button: Button
var back_button: Button
var error_text: String = ""
## Open act-complete screen, or null.
var act_complete: ActCompletePanel
## Open replay list, or null.
var gallery: CinematicGallery
var cinematics_button: Button

var _layout: BoxContainer
var _panel: PanelContainer
var _actions: BoxContainer
var _act_title: Label
## Second line of the act title; empty when the title stays in one line.
var _act_name: Label
var _emblem: TextureRect
var _column: VBoxContainer
var _status_dot: Panel
var _act_subtitle: Label
var _credits: Label
var _sectors: Label
var _mission_title: Label
var _status: Label
var _stars: Label
var _requires: Label


## Where a mission screen goes when the player leaves it: the campaign map inside a campaign,
## else the main menu.
static func exit_path(params: Dictionary) -> String:
	return PATH if params.get(CampaignService.PARAM) is CampaignService else MAIN_MENU


static func exit_params(params: Dictionary) -> Dictionary:
	if params.get(CampaignService.PARAM) is CampaignService:
		return {CampaignService.PARAM: params[CampaignService.PARAM]}
	return {}


func _ready() -> void:
	InputActions.install()
	Music.play_menu()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	campaign = load(CAMPAIGN)
	_open_session()
	_build()
	resized.connect(_apply_layout)
	_apply_layout()
	var flipped: Array[StringName] = []
	if session != null:
		flipped = session.take_last_flipped()
	view.setup(campaign, state, flipped)
	_wire_focus()
	var next: CampaignMissionDef = campaign.next_mission(state)
	select(next.id if next != null else campaign.missions[0].id)
	if view.buttons.has(selected):
		view.buttons[selected].grab_focus()
	if not flipped.is_empty():
		UiSounds.play(UiSounds.CONFIRM)
		create_tween().tween_property(view, ^"flip_progress", 1.0, FLIP_TIME_S)
	if session != null:
		var finished: CampaignActDef = campaign.act_finished_by(session.take_first_completion())
		var unlocked: Array[StringName] = session.take_last_unlocked()
		if finished != null:
			show_act_complete(finished, unlocked)
		elif play_cinematics:
			var pending: Array[StringName] = CinematicSchedule.on_map(campaign, state)
			if not pending.is_empty():
				play_cinematics_queue.call_deferred(pending, PATH)


## Opens the cinematic screen for `ids`; it returns to `next` (with this campaign session).
func play_cinematics_queue(ids: Array[StringName], next: String) -> void:
	var queue: Array = []
	for id: StringName in ids:
		queue.append(String(id))
	var params: Dictionary = {CinematicScreen.QUEUE_KEY: queue, CinematicScreen.NEXT_KEY: next}
	if session != null:
		params[CampaignService.PARAM] = session
		params[CinematicScreen.NEXT_PARAMS_KEY] = {CampaignService.PARAM: session}
	_go(CINEMATIC, params)


## Opens the act-complete screen over the map (modal until Continue).
func show_act_complete(finished: CampaignActDef, unlocked: Array[StringName]) -> void:
	var overlay: CenterContainer = CenterContainer.new()
	overlay.name = "ActCompleteOverlay"
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	var shade: ColorRect = ColorRect.new()
	shade.color = Color(UiKit.INK, 0.85)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	add_child(overlay)
	act_complete = ActCompletePanel.new(finished, campaign.act(finished.number + 1), unlocked)
	var last_act: bool = campaign.act(finished.number + 1) == null
	act_complete.closed.connect(_close_act_complete.bind(shade, overlay, last_act, finished.number))
	overlay.add_child(act_complete)
	act_complete.continue_button.grab_focus()


func _close_act_complete(shade: ColorRect, overlay: CenterContainer, last_act: bool, act_number: int) -> void:
	act_complete = null
	shade.queue_free()
	overlay.queue_free()
	if play_cinematics:
		play_cinematics_queue(CinematicSchedule.after_act(campaign, act_number), CREDITS if last_act else PATH)
		return
	if last_act:
		_go(CREDITS)
		return
	if view.buttons.has(selected):
		view.buttons[selected].grab_focus()


func _open_session() -> void:
	var active: Variant = SceneRouter.current_params.get(CampaignService.PARAM)
	if active is CampaignService:
		session = active
	else:
		var slot: int = Settings.get_value(&"general", &"last_slot")
		if slot < 1 or slot > 3:
			slot = DEFAULT_SLOT
		var opened: CampaignService = CampaignService.new()
		var err: Error = opened.open_slot(SaveService, slot)
		if err == OK:
			session = opened
		else:
			# Never replace an unreadable save: show the map read-only with the error.
			error_text = tr("CAMPAIGN_LOAD_ERROR") % [slot, error_string(err)]
	state = session.snapshot() if session != null else CampaignState.new()


## Shows `id` in the panel; Fly is enabled only for available or completed missions.
func select(id: StringName) -> void:
	var node: CampaignMissionDef = campaign.mission(id)
	if node == null:
		return
	selected = id
	var status: CampaignDef.Status = campaign.status(id, state)
	_mission_title.text = tr(node.title_key)
	_status.text = tr(STATUS_KEYS[status])
	_status_dot.self_modulate = STATUS_COLORS[status]
	view.show_selected(id)
	var stars: int = state.stars.get(String(id), 0)
	_stars.text = MissionHud.stars_text(stars)
	_stars.visible = status == CampaignDef.Status.COMPLETED
	var missing: PackedStringArray = PackedStringArray()
	for required: StringName in node.requires:
		if not CampaignDef.completed(required, state):
			missing.append(tr(campaign.mission(required).title_key))
	_requires.text = tr("CAMPAIGN_REQUIRES") % ", ".join(missing) if not missing.is_empty() else error_text
	_requires.visible = _requires.text != ""
	fly_button.disabled = status == CampaignDef.Status.LOCKED or session == null


## Pressing a node selects it and moves focus to Fly, so a second press starts the mission.
func _on_node_activated(id: StringName) -> void:
	select(id)
	if not fly_button.disabled:
		fly_button.grab_focus()


## Briefing parameters for the selected mission (mission path, the session and unlocked aircraft).
func briefing_params() -> Dictionary:
	var node: CampaignMissionDef = campaign.mission(selected)
	return {
		BriefingScreen.PARAMS_KEY: node.mission_path,
		CampaignService.PARAM: session,
		AircraftUnlocks.UNLOCKS_KEY: state.unlocked_aircraft.duplicate(),
	}


func fly() -> void:
	if fly_button.disabled:
		return
	_go(BRIEFING, briefing_params())


func go_back() -> void:
	_go(MAIN_MENU)


## Opens the replay list of the seen cinematics over the map.
func show_gallery() -> void:
	var shade: ColorRect = ColorRect.new()
	shade.color = Color(UiKit.INK, 0.85)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var overlay: CenterContainer = CenterContainer.new()
	overlay.name = "GalleryOverlay"
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)
	gallery = CinematicGallery.new(CinematicSchedule.replayable(state))
	gallery.closed.connect(_close_gallery.bind(shade, overlay))
	gallery.chosen.connect(_replay)
	overlay.add_child(gallery)
	if not gallery.buttons.is_empty():
		gallery.buttons[0].grab_focus()
	else:
		gallery.back_button.grab_focus()


func _close_gallery(shade: ColorRect, overlay: CenterContainer) -> void:
	gallery = null
	shade.queue_free()
	overlay.queue_free()
	cinematics_button.grab_focus()


func _replay(id: StringName) -> void:
	var ids: Array[StringName] = [id]
	play_cinematics_queue(ids, PATH)


func _unhandled_input(event: InputEvent) -> void:
	if act_complete != null or gallery != null:
		return
	if event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(InputActions.PAUSE):
		get_viewport().set_input_as_handled()
		go_back()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		go_back()


## True when the credits line is inside the visible part of the panel text (no scrolling needed).
func credits_visible() -> bool:
	var scroll: Control = _credits
	while not scroll is ScrollContainer:
		scroll = scroll.get_parent_control()
	return scroll.get_global_rect().encloses(_credits.get_global_rect())


## True when the panel sits under the map (tall screens such as 4:3 tablets).
func is_stacked() -> bool:
	return size.y > 0.0 and size.x / size.y < STACK_BELOW_ASPECT


func panel_rect() -> Rect2:
	return _panel.get_global_rect()


## Low panels (phones, and the one under the map on tablets) use small text and one line for the act title.
func is_tight() -> bool:
	return is_stacked() or UiScreenTheme.is_compact(size)


func _apply_layout() -> void:
	var stacked: bool = is_stacked()
	var tight: bool = is_tight()
	_layout.vertical = stacked
	# The low, wide panel has Fly and Back side by side, which leaves room for the text above them.
	_actions.vertical = not stacked
	_panel.size_flags_horizontal = Control.SIZE_FILL if stacked else Control.SIZE_SHRINK_END
	_panel.size_flags_vertical = Control.SIZE_SHRINK_END if stacked else Control.SIZE_SHRINK_CENTER
	_fit_panel()
	var act: CampaignActDef = campaign.act(campaign.current_act(state))
	var title: String = tr(act.title_key) if act != null else ""
	var split: int = -1 if tight else title.find(TITLE_DASH)
	_act_title.text = title if split < 0 else title.left(split + TITLE_DASH.length())
	_act_name.text = "" if split < 0 else title.substr(split + TITLE_DASH.length()).strip_edges()
	_act_name.visible = _act_name.text != ""
	_emblem.visible = not tight
	for child: Node in _column.get_children():
		if child is HSeparator:
			(child as HSeparator).visible = not tight and (child.name != &"NameLine" or _act_name.visible)
	for entry: Array in _labels():
		var label: Label = entry[0]
		var variation: StringName = entry[1]
		label.theme_type_variation = UiScreenTheme.small(variation, tight)


func _labels() -> Array[Array]:
	return [
		[_act_title, UiScreenTheme.TITLE],
		[_act_name, UiScreenTheme.TITLE],
		[_act_subtitle, UiScreenTheme.CYAN_NOTE],
		[_credits, UiScreenTheme.REWARD],
		[_sectors, UiScreenTheme.NOTE],
		[_mission_title, UiScreenTheme.HEADING],
		[_status, UiScreenTheme.NOTE],
		[_stars, UiScreenTheme.REWARD],
		[_requires, UiScreenTheme.DIM_NOTE],
	]


## Beside the map the panel is as tall as the map frame.
func _fit_panel() -> void:
	if is_stacked():
		_panel.custom_minimum_size = Vector2(0, PANEL_HEIGHT)
		return
	var room: float = _layout.size.y
	var height: float = clampf(view.frame_rect().size.y, minf(PANEL_MIN_HEIGHT, room), maxf(room, 0.0))
	_panel.custom_minimum_size = Vector2(PANEL_WIDTH, height)


func _build() -> void:
	add_child(UiScreenTheme.backdrop("screen_wall"))
	var margin: SafeAreaMargin = SafeAreaMargin.new()
	add_child(margin)
	_layout = BoxContainer.new()
	_layout.name = "Layout"
	margin.add_child(_layout)
	view = CampaignMapView.new()
	view.name = "MapView"
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.node_selected.connect(select)
	view.node_activated.connect(_on_node_activated)
	view.resized.connect(_fit_panel)
	_layout.add_child(view)
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.theme_type_variation = UiScreenTheme.MAP_PANEL
	_layout.add_child(_panel)
	# The text scrolls on short (phone) screens; Fly and Back stack so the panel stays narrow (M6-08)
	# and are pinned under it, always visible (QA F3).
	_column = UiKit.vbox(UiScreenTheme.COLUMN)
	_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var act: CampaignActDef = campaign.act(campaign.current_act(state))
	var held: int = campaign.owners(state).values().count(CampaignDef.BLUE)
	_act_title = UiScreenTheme.label("", UiScreenTheme.TITLE)
	_act_name = UiScreenTheme.label("", UiScreenTheme.TITLE)
	_act_subtitle = UiScreenTheme.label(tr(act.subtitle_key) if act != null else "", UiScreenTheme.CYAN_NOTE)
	_credits = UiKit.label(tr("CAMPAIGN_CREDITS") % state.credits, UiScreenTheme.REWARD)
	_sectors = UiScreenTheme.label(tr("CAMPAIGN_SECTORS") % [held, campaign.sectors.size()], UiScreenTheme.NOTE)
	_mission_title = UiScreenTheme.label("", UiScreenTheme.HEADING)
	_status = UiScreenTheme.label("", UiScreenTheme.NOTE)
	_stars = UiScreenTheme.label("", UiScreenTheme.REWARD)
	_requires = UiScreenTheme.label("", UiScreenTheme.DIM_NOTE)
	_emblem = UiScreenTheme.image(UiScreenTheme.picture("icon_emblem"), Vector2(104, 76))
	_emblem.modulate = Color(1, 1, 1, 0.6)
	_column.add_child(_row([_act_title, _emblem]))
	_column.add_child(HSeparator.new())
	_column.add_child(_act_name)
	var name_line: HSeparator = HSeparator.new()
	name_line.name = "NameLine"
	_column.add_child(name_line)
	_column.add_child(_act_subtitle)
	_column.add_child(HSeparator.new())
	_column.add_child(_row([_credits, UiScreenTheme.image(UiScreenTheme.picture("icon_medal"), Vector2(30, 42))]))
	_column.add_child(HSeparator.new())
	_column.add_child(_sectors)
	var strip: PanelContainer = PanelContainer.new()
	strip.theme_type_variation = UiScreenTheme.BRACKETS
	strip.add_child(_mission_title)
	_column.add_child(strip)
	_status_dot = Panel.new()
	_status_dot.theme_type_variation = UiScreenTheme.DOT
	_status_dot.custom_minimum_size = Vector2(13, 13)
	_status_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_column.add_child(_row([_status_dot, _status]))
	_column.add_child(_stars)
	_column.add_child(_requires)
	fly_button = UiScreenTheme.button(tr("CAMPAIGN_FLY"), fly, UiSounds.CONFIRM, UiScreenTheme.GOLD_BUTTON)
	fly_button.name = "FlyButton"
	back_button = UiScreenTheme.button(tr("CAMPAIGN_BACK"), go_back, UiSounds.BACK, UiScreenTheme.STEEL_BUTTON, "back")
	back_button.name = "BackButton"
	cinematics_button = UiScreenTheme.button(
		tr("CAMPAIGN_CINEMATICS"), show_gallery, UiSounds.TAP, UiScreenTheme.STEEL_BUTTON, "film"
	)
	cinematics_button.name = "CinematicsButton"
	cinematics_button.visible = not CinematicSchedule.replayable(state).is_empty()
	_column.add_child(cinematics_button)
	_actions = BoxContainer.new()
	_actions.theme_type_variation = UiTheme.MENU_BOX
	for button: Button in [fly_button, back_button]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_actions.add_child(button)
	_panel.add_child(UiKit.pinned_column(_column, _actions))


static func _row(parts: Array[Control]) -> HBoxContainer:
	var row: HBoxContainer = UiKit.hbox(UiScreenTheme.ROW)
	for part: Control in parts:
		row.add_child(part)
	return row


## Node buttons in campaign order, then Fly and Back, as one focus loop (gamepad and keyboard).
func _wire_focus() -> void:
	var chain: Array[Button] = []
	for node: CampaignMissionDef in campaign.missions:
		chain.append(view.buttons[node.id])
	chain.append(fly_button)
	if cinematics_button.visible:
		chain.append(cinematics_button)
	chain.append(back_button)
	UiKit.focus_chain(chain)


## Scene change through SceneRouter; `navigate = false` only reports it (tests).
func _go(path: String, params: Dictionary = {}) -> void:
	navigation_requested.emit(path)
	if navigate:
		SceneRouter.goto(path, params)
