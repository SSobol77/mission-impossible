# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Layout pass probe (M6-08): opens every screen at the current window size, runs LayoutAudit
## (offscreen, safe area, 48 dp touch targets, overlapping controls) and saves a screenshot.
## Screens: main menu (+ settings, slot picker), campaign map, briefing, hangar, mission HUD with
## touch controls (+ pause, pause settings), results, and the multiplayer pages with a second player
## over the loopback address (M9-06). The campaign uses a throwaway save directory,
## never the player's saves.
## Run (one aspect ratio per run, see tools/probe_layout.sh for the AVD set):
##   PROBE_LABEL=phone_20_9 PROBE_DP_HEIGHT=411 PROBE_SCREENSHOT_DIR=/tmp/layout \
##   xvfb-run -a godot --rendering-driver opengl3 --resolution 2400x1080 --path . \
##     res://tools/probe_layout.tscn -- --touch
## Env: PROBE_DP_HEIGHT (landscape height of the emulated screen in dp, default 411),
##      PROBE_CUTOUT_PX ("left,top,right,bottom" window pixels: simulated display cutout),
##      PROBE_SHOTS (comma list to run a subset), PROBE_VIEW (behind, above),
##      PROBE_SCREENSHOT_DIR (no screenshots when unset),
##      PROBE_LOCALE (M7-08: a language tag of res://i18n such as "ru" or "zh-Hans", or "pseudo" for
##      Godot's pseudolocalisation of English: accents plus 35 % longer texts in [brackets]),
##      PROBE_SIDE=red (M8-35: the campaign is flown for the Red clans),
##      PROBE_TEXT_SCALE (M7-09 accessibility text scale, 0.8-1.5),
##      PROBE_FOCUS_MAP=1 (M8-23: prints where each arrow key leads from every item).
## Prints one JSON line per screen and a summary; exit 1 when any screen has a layout issue.
extends Node

const MAIN_MENU: String = "res://src/ui/main_menu/main_menu.tscn"
const BRIEFING: String = "res://src/ui/mission/briefing.tscn"
const HANGAR: String = "res://src/ui/mission/hangar.tscn"
const MISSION: String = "res://src/mission/mission_sandbox.tscn"
const DOGFIGHT: String = "res://src/mission/dogfight_sandbox.tscn"
const TEST_FLIGHT: String = "res://src/mission/test_flight.tscn"
const MISSION_DEF: String = "res://content/missions/m03/mission.tres"
## Mission with a hangar stop.
const SWAP_MISSION_DEF: String = "res://content/missions/m20/mission.tres"
const MP_ADDRESS: String = "192.168.100.200"
const SAVE_DIR: String = "user://probe_layout_save"
const SETTLE_FRAMES: int = 30
const AFTER_SETUP_FRAMES: int = 20
const TIMEOUT_S: float = 30.0
## Longest radio line in Polish and Russian.
const LONG_RADIO_KEY: StringName = &"MSG_M17_RECON"
## Pseudolocalisation exposes clipped or overflowing text: every text grows by PSEUDO_EXPANSION.
const PSEUDO_EXPANSION: float = 0.35

var _shots: Array[Shot] = []
var _index: int = -1
var _phase: int = 0
var _frames: int = 0
var _elapsed: float = 0.0
var _label: String = "window"
var _dp_height: float = 411.0
var _locale: String = "en"
var _dir: String = ""
var _failures: int = 0
var _store: SlotStore
var _campaign: CampaignService
## Second player of the multiplayer shots.
var _slots: SlotStore = SlotStore.new()
var _peer: DuelLink


class Shot:
	extends RefCounted
	var name: String
	var path: String
	var params: Dictionary
	var setup: String

	func _init(p_name: String, p_path: String, p_params: Dictionary, p_setup: String = "") -> void:
		name = p_name
		path = p_path
		params = p_params
		setup = p_setup


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_label = OS.get_environment("PROBE_LABEL") if OS.has_environment("PROBE_LABEL") else _label
	if OS.get_environment("PROBE_DP_HEIGHT").is_valid_float():
		_dp_height = OS.get_environment("PROBE_DP_HEIGHT").to_float()
	UiScale.emulate(_dp_height)
	_apply_locale(OS.get_environment("PROBE_LOCALE"))
	if OS.get_environment("PROBE_TEXT_SCALE").is_valid_float():
		Accessibility.set_text_scale(OS.get_environment("PROBE_TEXT_SCALE").to_float())
	_dir = OS.get_environment("PROBE_SCREENSHOT_DIR")
	if _dir != "":
		DirAccess.make_dir_recursive_absolute(_dir)
	var cutout: PackedStringArray = OS.get_environment("PROBE_CUTOUT_PX").split(",", false)
	if cutout.size() == 4:
		SafeArea.simulate(
			Vector4(cutout[0].to_float(), cutout[1].to_float(), cutout[2].to_float(), cutout[3].to_float())
		)
	var view: String = OS.get_environment("PROBE_VIEW")
	Settings.set_value(&"controls", &"flight_view", StringName(view) if view != "" else FlightView.BEHIND)
	_open_campaign()
	_shots = _all_shots()
	if OS.has_environment("PROBE_SHOTS"):
		var wanted: PackedStringArray = OS.get_environment("PROBE_SHOTS").split(",", false)
		_shots = _shots.filter(func(shot: Shot) -> bool: return wanted.has(shot.name))
	_start.call_deferred()


func _apply_locale(wanted: String) -> void:
	if wanted == "":
		return
	_locale = wanted
	if wanted == "pseudo":
		TranslationServer.set_locale("en")
		ProjectSettings.set_setting("internationalization/pseudolocalization/expansion_ratio", PSEUDO_EXPANSION)
		ProjectSettings.set_setting("internationalization/pseudolocalization/replace_with_accents", true)
		ProjectSettings.set_setting("internationalization/pseudolocalization/skip_placeholders", true)
		TranslationServer.pseudolocalization_enabled = true
		TranslationServer.reload_pseudolocalization()
	elif Localization.has_locale(wanted):
		TranslationServer.set_locale(Localization.godot_locale(wanted))
	else:
		push_error("probe_layout: unknown PROBE_LOCALE '%s' (languages: %s)" % [wanted, Localization.locales()])


func _start() -> void:
	# Hand the "current scene" role to a placeholder so scene changes do not free the probe.
	var placeholder: Node = Node.new()
	placeholder.name = "ProbePlaceholder"
	get_tree().root.add_child(placeholder)
	get_tree().current_scene = placeholder
	_next()


func _open_campaign() -> void:
	_remove_save_dir()
	_store = SlotStore.new()
	_store.directory = SAVE_DIR
	add_child(_store)
	_campaign = CampaignService.new()
	var err: Error = _campaign.open_slot(_store, 1)
	if err != OK:
		push_error("probe_layout: cannot open the throwaway campaign: %s" % error_string(err))
		return
	if OS.get_environment("PROBE_SIDE") == Team.name_of(Team.Faction.RED):
		_campaign.choose_side(Team.Faction.RED)
	# The map would open the intro cinematic in a windowed run (M7-11); the probe measures the map itself.
	for id: StringName in CinematicSchedule.story_order():
		_campaign.mark_cinematic_seen(id)


func _all_shots() -> Array[Shot]:
	var campaign: Dictionary = {CampaignService.PARAM: _campaign}
	var mission: Dictionary = {MissionController.PARAMS_KEY: MISSION_DEF, CampaignService.PARAM: _campaign}
	var swap: Dictionary = {MissionController.PARAMS_KEY: SWAP_MISSION_DEF, CampaignService.PARAM: _campaign}
	return [
		Shot.new("menu", MAIN_MENU, {}),
		Shot.new("menu_settings", MAIN_MENU, {}, "open_settings"),
		Shot.new("menu_settings_graphics", MAIN_MENU, {}, "settings_tab_1"),
		Shot.new("menu_settings_audio", MAIN_MENU, {}, "settings_tab_2"),
		Shot.new("menu_settings_access", MAIN_MENU, {}, "settings_tab_4"),
		Shot.new("menu_help", MAIN_MENU, {}, "help"),
		Shot.new("menu_credits", MAIN_MENU, {}, "credits"),
		Shot.new("menu_dogfight", MAIN_MENU, {}, "dogfight"),
		Shot.new("gallery", CampaignMap.PATH, campaign, "gallery"),
		Shot.new("menu_slots", MAIN_MENU, {}, "open_slot_picker"),
		Shot.new("menu_sides", MAIN_MENU, {}, "ask_side"),
		Shot.new("map", CampaignMap.PATH, campaign),
		Shot.new("act_complete", CampaignMap.PATH, campaign, "act_complete"),
		Shot.new("campaign_report", CreditsScreen.PATH, {}),
		Shot.new("campaign_end", CreditsScreen.PATH, {}, "campaign_end"),
		Shot.new("briefing", BRIEFING, mission),
		Shot.new("hangar", HANGAR, mission),
		Shot.new("mission", MISSION, mission),
		Shot.new("mission_radio", MISSION, mission, "radio"),
		Shot.new("dogfight", DOGFIGHT, {}, "feed"),
		Shot.new("test_flight", TEST_FLIGHT, {}),
		Shot.new("pause", MISSION, mission, "pause"),
		Shot.new("pause_settings", MISSION, mission, "pause_settings"),
		Shot.new("pause_quit", MISSION, mission, "pause_quit"),
		Shot.new("swap", MISSION, swap, "swap"),
		Shot.new("results", MISSION, mission, "results"),
		Shot.new("results_failed", MISSION, mission, "results_failed"),
		Shot.new("mp_home", MultiplayerScreen.PATH, {}),
		Shot.new("mp_setup", MultiplayerScreen.PATH, {}, "mp_setup"),
		Shot.new("mp_hosting", MultiplayerScreen.PATH, {}, "mp_hosting"),
		Shot.new("mp_join", MultiplayerScreen.PATH, {}, "mp_join"),
		Shot.new("mp_code", MultiplayerScreen.PATH, {}, "mp_code"),
		Shot.new("mp_lobby", MultiplayerScreen.PATH, {}, "mp_lobby"),
		Shot.new("mp_duel", MultiplayerScreen.PATH, {}, "mp_duel"),
		Shot.new("mp_leave", MultiplayerScreen.PATH, {}, "mp_leave"),
		Shot.new("mp_result", MultiplayerScreen.PATH, {}, "mp_result"),
		Shot.new("mp_error", MultiplayerScreen.PATH, {}, "mp_error"),
		Shot.new("mp_home_online", MultiplayerScreen.PATH, {}, "mp_home_online"),
		Shot.new("mp_room", MultiplayerScreen.PATH, {}, "mp_room"),
		Shot.new("mp_room_code", MultiplayerScreen.PATH, {}, "mp_room_code"),
		Shot.new("mp_error_online", MultiplayerScreen.PATH, {}, "mp_error_online"),
	]


func _next() -> void:
	_index += 1
	if _index >= _shots.size():
		_finish()
		return
	_phase = 0
	_frames = 0
	_elapsed = 0.0
	if _peer != null:
		_peer.stop()
		_peer = null
	var shot: Shot = _shots[_index]
	GameClock.set_paused(false)
	SceneRouter.goto(shot.path, shot.params)


func _physics_process(_delta: float) -> void:
	if _peer == null:
		return
	_peer.poll()
	var screen: MultiplayerScreen = get_tree().current_scene as MultiplayerScreen
	if screen != null and _shots[_index].setup in ["mp_duel", "mp_leave", "mp_result"]:
		# No-ops unless both sides are in the lobby.
		if screen.page == MultiplayerScreen.Page.LOBBY and _peer.session != null:
			_peer.session.set_ready()
			screen.game.set_ready()


## True when the multiplayer shot shows its page; the last step is taken here.
func _multiplayer_ready(screen: MultiplayerScreen, setup: String) -> bool:
	match setup:
		"mp_lobby":
			return screen.page == MultiplayerScreen.Page.LOBBY
		"mp_duel":
			if screen.page != MultiplayerScreen.Page.PLAYING:
				return false
			# With the lock warning, which shares the top of the screen with the score.
			for node: Node in screen.find_children("*", "LockWarning", true, false):
				(node as LockWarning).set_threat(1, 0)
			return true
		"mp_leave":
			if screen.page == MultiplayerScreen.Page.PLAYING:
				screen.go_back()
			return screen.page == MultiplayerScreen.Page.LEAVE
		"mp_result":
			if screen.page == MultiplayerScreen.Page.PLAYING:
				screen.game.match_ended.emit(Team.Faction.BLUE)
			return screen.page == MultiplayerScreen.Page.RESULT
	return true


func _process(delta: float) -> void:
	if _index < 0 or _index >= _shots.size():
		return
	_elapsed += delta
	var shot: Shot = _shots[_index]
	if _elapsed > TIMEOUT_S:
		_report(shot, null, "timeout")
		_next()
		return
	var scene: Node = get_tree().current_scene
	if SceneRouter.is_loading() or scene == null or scene.scene_file_path != shot.path:
		return
	_frames += 1
	if _phase == 0 and _frames >= SETTLE_FRAMES:
		_setup(scene, shot.setup)
		_phase = 1
		_frames = 0
	elif _phase == 1 and scene is MultiplayerScreen and not _multiplayer_ready(scene as MultiplayerScreen, shot.setup):
		_frames = 0
	elif _phase == 1 and _frames >= AFTER_SETUP_FRAMES:
		_phase = 2
		await _capture(scene, shot)
		_next()


## Slots with a campaign, a damaged file and nothing, in a folder of the probe's own.
func _open_slots(menu: MainMenu) -> void:
	_slots.directory = "user://probe_slots_%d" % OS.get_process_id()
	var state: CampaignState = CampaignState.new()
	state.stars = {"m00": 3, "m01": 2, "m02": 3, "m03": 1, "m04": 2}
	state.credits = 12480
	_slots.save_slot(1, SaveData.new(state.to_dict()))
	var broken: FileAccess = FileAccess.open(_slots.directory.path_join("slot_2.json"), FileAccess.WRITE)
	broken.store_string("{")
	broken.close()
	menu.slot_picker.store = _slots
	menu.open_slot_picker()
	for file: String in DirAccess.get_files_at(_slots.directory):
		DirAccess.remove_absolute(_slots.directory.path_join(file))
	DirAccess.remove_absolute(_slots.directory)


func _setup(scene: Node, setup: String) -> void:
	match setup:
		"open_settings":
			scene.call(setup)
		"settings_tab_1", "settings_tab_2", "settings_tab_4":
			(scene as MainMenu).open_settings()
			(scene as MainMenu).settings_panel.tabs.current_tab = setup.right(1).to_int()
		"help":
			(scene.find_child("HelpButton") as Button).pressed.emit()
		"credits":
			(scene.find_child("CreditsButton") as Button).pressed.emit()
		"dogfight":
			(scene.find_child("DogfightButton") as Button).pressed.emit()
		"act_complete":
			var map: CampaignMap = scene as CampaignMap
			var unlocked: Array[StringName] = [&"blue_scout_t2", &"blue_fighter_t2", &"blue_bomber_t2"]
			map.show_act_complete(map.campaign.act(1), unlocked)
		"campaign_end":
			# The longest line of the credits.
			(scene as CreditsScreen).set_process(false)
			(scene as CreditsScreen).show_page(3)
		"swap":
			var controller: MissionController = scene.get_node(^"MissionController") as MissionController
			controller.aircraft_swap.set_physics_process(false)
			controller.aircraft_swap.available = true
			(scene.find_child("HangarOverlay") as HangarOverlay).open()
		"gallery":
			(scene as CampaignMap).show_gallery()
		"open_slot_picker":
			_open_slots(scene as MainMenu)
		"ask_side":
			_open_slots(scene as MainMenu)
			(scene as MainMenu).slot_picker.buttons[0].pressed.emit()
		"feed":
			var fight: CombatSession = (scene as FlightSandbox).combat_session
			for i: int in 4:
				fight.kill_feed.append("%s>red_fighter_t1" % CombatSession.unit_id(fight.player))
		"radio":
			var message: ShowMessageActionDef = ShowMessageActionDef.new()
			message.text_key = LONG_RADIO_KEY
			message.duration_s = 60.0
			var box: HudRadioBox = (scene.get_node(^"MissionHud") as MissionHud).radio_box()
			box.sounds_enabled = false
			# Skip the mission's own opening lines.
			while box.on_air != null:
				box._process(60.0)
			box.enqueue(message)
			(scene.get_node(^"MissionHud") as MissionHud).wingman_radial.set_open(true)
		"pause":
			(scene.get_node(^"PauseMenu") as PauseMenu).open()
		"pause_settings":
			var pause: PauseMenu = scene.get_node(^"PauseMenu") as PauseMenu
			pause.open()
			pause.open_settings()
		"mp_setup":
			(scene as MultiplayerScreen).show_setup()
		"mp_hosting", "mp_lobby", "mp_duel", "mp_leave", "mp_result":
			var screen: MultiplayerScreen = scene as MultiplayerScreen
			screen.fixed_addresses = [MP_ADDRESS]
			# An earlier run may have left the online choice behind.
			Settings.set_value(&"multiplayer", &"link", MultiplayerScreen.LINK_WIFI)
			screen.show_hosting()
			if setup != "mp_hosting":
				_peer = DuelLink.new(DuelIdentity.hello(screen.def, 1, 0))
				# The port differs when several probes run at the same time.
				var port: int = LanAddress.decode(screen.link.codes()[0])["port"]
				_peer.join("127.0.0.1", port)
		"mp_join":
			(scene as MultiplayerScreen).fixed_addresses = [MP_ADDRESS]
			Settings.set_value(&"multiplayer", &"link", MultiplayerScreen.LINK_WIFI)
			(scene as MultiplayerScreen).show_join()
		"mp_code":
			Settings.set_value(&"multiplayer", &"link", MultiplayerScreen.LINK_WIFI)
			(scene as MultiplayerScreen).show_code()
		"mp_home_online", "mp_room", "mp_room_code", "mp_error_online":
			_setup_online(scene as MultiplayerScreen, setup)
		"mp_error":
			# The longest text.
			(scene as MultiplayerScreen).show_error(EnetTransport.REASON_UNREACHABLE)
		"pause_quit":
			(scene.get_node(^"PauseMenu") as PauseMenu).open()
			(scene.get_node(^"PauseMenu") as PauseMenu).ask_quit()
		"results_failed":
			var lost: MissionResult = MissionResult.new()
			lost.outcome = MissionResult.Outcome.FAILURE
			lost.reason = MissionResult.Reason.PRIMARY_FAILED
			lost.kills = 3
			lost.time_s = 95.0
			# Shows the warning in place of the credits.
			lost.campaign_error = ERR_FILE_CANT_WRITE
			(scene.find_child("ResultsScreen", true, false) as ResultsScreen).show_result(lost)
		"results":
			var result: MissionResult = MissionResult.new()
			result.outcome = MissionResult.Outcome.SUCCESS
			result.reason = MissionResult.Reason.PRIMARY_COMPLETED
			result.stars = 3
			result.star_reasons = PackedStringArray(["no_damage", "all_secondaries"])
			result.kills = 12
			result.time_s = 384.0
			result.credits = 450
			(scene.find_child("ResultsScreen", true, false) as ResultsScreen).show_result(result)


## Internet play with a service address that nobody calls.
func _setup_online(screen: MultiplayerScreen, setup: String) -> void:
	screen.link.service_url = "ws://127.0.0.1:9"
	Settings.set_value(&"multiplayer", &"link", MultiplayerScreen.LINK_INTERNET)
	match setup:
		"mp_home_online":
			screen.show_home()
		"mp_room":
			screen._show_room()
			screen._on_room_opened("ABC234")
		"mp_room_code":
			screen.show_code()
		"mp_error_online":
			# The longest text.
			screen.show_error(WebRtcTransport.REASON_NO_ROUTE)


func _capture(scene: Node, shot: Shot) -> void:
	# Measure what the screenshot shows: earlier in a frame the aircraft has moved but the camera has not.
	await RenderingServer.frame_post_draw
	var viewport_rect: Rect2 = get_viewport().get_visible_rect()
	var safe: Rect2 = SafeArea.rect_in(viewport_rect.size, Vector2(DisplayServer.window_get_size()))
	var px_per_dp: float = viewport_rect.size.y / _dp_height
	var report: LayoutAudit.Report = LayoutAudit.audit(_audited(scene), viewport_rect, safe, px_per_dp)
	if shot.setup == "radio":
		report.issues.append_array(_radio_issues(scene.get_node(^"MissionHud") as MissionHud))
	if scene.has_node(^"MissionHud") and shot.setup in ["", "radio"]:
		report.issues.append_array(_arrow_issues(scene.get_node(^"MissionHud") as MissionHud))
	if shot.setup in ["", "radio", "feed"]:
		report.issues.append_array(_panel_issues(scene))
	report.issues.append_array(_focus_issues(scene))
	# Extreme text sizes scroll; at up to 150 % the credits must be readable at once (not for padded pseudo text).
	if scene is CampaignMap and (scene as CampaignMap).is_stacked() and _locale != "pseudo":
		if not (scene as CampaignMap).credits_visible():
			report.issues.append("credits line is cut off")
	if _dir != "":
		var path: String = _dir.path_join("%s_%s.png" % [_label, shot["name"]])
		get_viewport().get_texture().get_image().save_png(path)
	_report(shot, report, "")


## An open film list, act report, aircraft swap or pause window covers the screen below, whose buttons then
## take no input.
static func _audited(scene: Node) -> Node:
	var map: CampaignMap = scene as CampaignMap
	if map != null and map.gallery != null:
		return map.gallery
	if map != null and map.act_complete != null:
		return map.act_complete
	var swap: HangarOverlay = scene.find_child("HangarOverlay") as HangarOverlay
	if swap != null and swap.is_open():
		return swap
	var pause: PauseMenu = scene.get_node_or_null(^"PauseMenu") as PauseMenu
	return pause if pause != null and pause.is_open() else scene


## Arrow keys (M8-23): every item leads somewhere in all four directions, all items are reached from the first one,
## and the focus stays inside an open window. A screen that is flown has no items.
func _focus_issues(scene: Node) -> PackedStringArray:
	var issues: PackedStringArray = []
	var items: Array[MenuFocus.Item] = MenuFocus.items(get_tree().root)
	var is_flight: bool = (scene is FlightSandbox or _shots[_index].setup == "mp_duel") and not GameClock.is_paused()
	if is_flight or items.is_empty():
		for item: MenuFocus.Item in items:
			issues.append("%s takes the arrow keys in flight" % LayoutAudit.describe(item.control))
		return issues
	var first: MenuFocus.Item = MenuFocus.find(get_viewport().gui_get_focus_owner(), items)
	if first == null:
		issues.append("nothing has the focus")
		first = items[0]
	var audited: Node = _audited(scene)
	var reached: Array[MenuFocus.Item] = [first]
	var at: int = 0
	while at < reached.size():
		for direction: Vector2 in MenuNavigator.SIDES:
			var target: MenuFocus.Item = MenuFocus.next(reached[at], direction, items)
			if target == null:
				if items.size() > 1:
					issues.append("%s has no way to %s" % [LayoutAudit.describe(reached[at].control), direction])
			elif not reached.has(target):
				reached.append(target)
		at += 1
	for item: MenuFocus.Item in items:
		if not reached.has(item):
			issues.append("arrow keys do not reach %s" % LayoutAudit.describe(item.control))
		if not audited.is_ancestor_of(item.control):
			issues.append("%s under the open window takes the focus" % LayoutAudit.describe(item.control))
	if OS.has_environment("PROBE_FOCUS_MAP"):
		_print_focus_map(items)
	return issues


func _print_focus_map(items: Array[MenuFocus.Item]) -> void:
	for item: MenuFocus.Item in items:
		var ways: PackedStringArray = []
		for direction: Vector2 in MenuNavigator.SIDES:
			var target: MenuFocus.Item = MenuFocus.next(item, direction, items)
			ways.append("-" if target == null else String(target.control.name))
		print("  %s: left %s, right %s, up %s, down %s" % ([String(item.control.name)] + Array(ways)))


## Edge arrows and their distance labels must not cover the text at the top of the screen.
func _arrow_issues(hud: MissionHud) -> PackedStringArray:
	var issues: PackedStringArray = []
	for arrow: Rect2 in hud.indicators().placed:
		for text: Rect2 in hud.indicators().avoid:
			if arrow.intersects(text):
				issues.append("target arrow %s covers text %s" % [arrow, text])
	return issues


## The radio box must not cover the radar, the status panel, a touch button or the player's aircraft (QA F4).
func _radio_issues(hud: MissionHud) -> PackedStringArray:
	var issues: PackedStringArray = []
	var box: Rect2 = hud.radio_box().get_global_rect()
	var others: Dictionary[String, Rect2] = {
		"radar": hud.radar().get_global_rect(),
		"status": hud.health_bar().get_global_rect().merge((hud.band_gauge() as Control).get_global_rect()),
	}
	var touch: TouchControls = (hud.get_parent().get_node(^"SandboxMenu") as SandboxMenu).touch_controls
	if touch != null:
		var to_canvas: Transform2D = touch.get_global_transform_with_canvas()
		others["throttle lever"] = to_canvas * touch.layout.lever_rect
		for button: TouchLayout.TouchButton in touch.layout.centers:
			others["button %d" % button] = to_canvas * HudTouchGeometry.button_rect(touch.layout, button)
		var toggle: Rect2 = hud.wingman_radial.toggle_button.get_global_rect()
		for button: String in others:
			if hud.wingman_radial.visible and toggle.intersects(others[button]):
				issues.append("wingman button covers %s" % button)
	for other: String in others:
		if box.intersects(others[other]):
			issues.append("radio box covers %s" % other)
	# Pseudolocalisation pads the line to 7 rows on 16:9, longer than any real one: not checked here.
	if touch != null and _locale != "pseudo" and box.intersects(_aircraft_rect(hud.get_parent() as FlightSandbox)):
		issues.append("radio box covers the player's aircraft")
	return issues


## The panels of the view behind the aircraft must not cover each other or leave the screen (M8-21).
func _panel_issues(scene: Node) -> PackedStringArray:
	var issues: PackedStringArray = []
	var panels: Dictionary[String, Control] = {}
	var pilot: PilotHud
	var rects: Dictionary[String, Rect2] = {}
	if scene.has_node(^"MissionHud"):
		var hud: MissionHud = scene.get_node(^"MissionHud")
		pilot = hud.pilot_hud
		panels = {"radio": hud.radio_box(), "wingman button": hud.wingman_radial.toggle_button}
		rects = {"objectives": hud.objective_tracker().text_rect(), "clock": hud._timer.text_rect()}
	elif scene.has_node(^"CombatHud"):
		var hud: CombatHud = scene.get_node(^"CombatHud")
		pilot = hud.pilot_hud
		panels = {"feed": hud._feed}
		rects = {"objectives": hud._objectives.text_rect(), "clock": hud._timer.text_rect()}
	if pilot == null or not pilot.visible:
		return issues
	panels.merge({"gauge": pilot.gauge, "map": pilot.map, "status": pilot.status, "compass": pilot.compass})
	panels.merge({"horizon": pilot.horizon, "altimeter": pilot.altimeter, "engine": pilot.engine})
	panels["switches"] = pilot.switches
	for title: String in panels:
		if panels[title].is_visible_in_tree():
			rects[title] = panels[title].get_global_rect()
	var screen: Rect2 = get_viewport().get_visible_rect().grow(1.0)
	var names: Array[String] = rects.keys()
	for i: int in names.size():
		if not screen.encloses(rects[names[i]]):
			issues.append("%s leaves the screen" % names[i])
		for j: int in range(i + 1, names.size()):
			if rects[names[i]].intersects(rects[names[j]]):
				issues.append("%s covers %s" % [names[i], names[j]])
	return issues


## Screen rectangle of the player's aircraft model (its vertices: bounding boxes are larger).
func _aircraft_rect(sandbox: FlightSandbox) -> Rect2:
	var camera: Camera3D = sandbox.camera_rig.camera
	var points: PackedVector2Array = []
	for node: Node in sandbox.aircraft.get_node(^"Model").find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = node as MeshInstance3D
		if mesh.is_visible_in_tree() and mesh.mesh != null:
			var pose: Transform3D = mesh.get_global_transform_interpolated()
			for vertex: Vector3 in mesh.mesh.get_faces():
				points.append(camera.unproject_position(pose * vertex))
	if points.is_empty():
		return Rect2()
	var rect: Rect2 = Rect2(points[0], Vector2.ZERO)
	for point: Vector2 in points:
		rect = rect.expand(point)
	return rect


func _report(shot: Shot, report: LayoutAudit.Report, error: String) -> void:
	var ok: bool = error == "" and report != null and report.passed()
	if not ok:
		_failures += 1
	var line: Dictionary = {
		"label": _label,
		"locale": _locale,
		"screen": shot.name,
		"ok": ok,
		"viewport": str(get_viewport().get_visible_rect().size),
		"window": str(DisplayServer.window_get_size()),
	}
	if report != null:
		line["controls"] = report.controls
		line["interactive"] = report.interactive
		line["min_target_dp"] = snappedf(report.min_target_dp, 0.1) if report.interactive > 0 else 0.0
		line["issues"] = Array(report.issues)
	if error != "":
		line["error"] = error
	print(JSON.stringify(line))


func _finish() -> void:
	_slots.free()
	print("probe_layout %s (%s): %d screens, %d with issues" % [_label, _locale, _shots.size(), _failures])
	TranslationServer.pseudolocalization_enabled = false
	Accessibility.set_text_scale(1.0)
	GameClock.set_paused(false)
	SafeArea.simulate(Vector4.ZERO)
	UiScale.emulate(0.0)
	_remove_save_dir()
	get_tree().quit(1 if _failures > 0 else 0)


func _remove_save_dir() -> void:
	var dir: DirAccess = DirAccess.open(SAVE_DIR)
	if dir == null:
		return
	for file: String in dir.get_files():
		dir.remove(file)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_DIR))
