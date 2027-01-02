# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Multiplayer screens (M9-06): host, side and map (M9-13), join, address code, lobby, duel, result and every failure of
## docs/12-multiplayer.md §5. One page at a time; the duel runs in a DuelGame child under the pages.
##
## Sockets are open only while this screen needs them: hosting, searching, or a session. A network
## match cannot pause, so the menu over a running duel only takes the controls away.
class_name MultiplayerScreen
extends Control

## Emitted before the scene change (tests follow the flow through it).
signal navigation_requested(path: String)
signal page_changed(page: Page)

enum Page { HOME, SETUP, HOSTING, JOIN, CODE, CONNECTING, LOBBY, PLAYING, LEAVE, RESULT, ERROR }

const PATH: String = "res://src/ui/multiplayer/multiplayer.tscn"
const MAIN_MENU: String = "res://src/ui/main_menu/main_menu.tscn"
const DUEL: DuelDef = preload("res://content/multiplayer/duel.tres")
## This side sent the app to the background, which ends a duel.
const REASON_OWN_BACKGROUND: StringName = &"own_background"
## Next step for each end of a session; unknown reasons read as a lost connection.
const ERROR_KEYS: Dictionary[StringName, StringName] = {
	NetSession.REASON_LOST: &"MP_ERR_LOST",
	NetSession.REASON_CONTENT: &"MP_ERR_CONTENT",
	NetSession.REASON_BUSY: &"MP_ERR_BUSY",
	NetSession.REASON_PROTOCOL: &"MP_ERR_PROTOCOL",
	NetSession.REASON_QUIT: &"MP_ERR_QUIT",
	NetSession.REASON_MATCH_OVER: &"MP_ERR_QUIT",
	NetSession.REASON_BACKGROUND: &"MP_ERR_BACKGROUND",
	EnetTransport.REASON_UNREACHABLE: &"MP_ERR_UNREACHABLE",
	REASON_OWN_BACKGROUND: &"MP_ERR_OWN_BACKGROUND",
	DuelLink.REASON_NO_NETWORK: &"MP_ERR_NO_NETWORK",
	DuelLink.REASON_NO_SOCKET: &"MP_ERR_NO_SOCKET",
	WebRtcTransport.REASON_NO_ROOM: &"MP_ERR_NO_ROOM",
	WebRtcTransport.REASON_EXPIRED: &"MP_ERR_ROOM_EXPIRED",
	WebRtcTransport.REASON_RATE: &"MP_ERR_RATE",
	WebRtcTransport.REASON_NO_SERVICE: &"MP_ERR_NO_SERVICE",
	WebRtcTransport.REASON_NO_ROUTE: &"MP_ERR_NO_ROUTE",
}
## Heights of the owner's pictures in viewport units; phones use what the contents need.
const TEXT_BOX_HEIGHT: float = 136.0
const LINK_BOX_HEIGHT: float = 163.0
const COMPACT_LINK_BOX_HEIGHT: float = 124.0
const ACTION_HEIGHT: float = 87.0
const SINGLE_ACTION_WIDTH: float = 382.0
const LINK_WIFI: StringName = &"wifi"
const LINK_INTERNET: StringName = &"internet"
## Connection types in the order of the buttons (docs/12 §2.4). Bluetooth is shown but cannot be chosen
## until M9-11 (user, 2026-12-23).
const LINK_KEYS: Dictionary[StringName, String] = {
	LINK_WIFI: "MP_LINK_WIFI",
	LINK_INTERNET: "MP_LINK_INTERNET",
	&"bluetooth": "MP_LINK_BLUETOOTH",
}
const LINK_ICONS: Dictionary[StringName, String] = {
	LINK_WIFI: "icon_wifi", LINK_INTERNET: "icon_globe", &"bluetooth": "icon_bluetooth"
}

const SIDES: Array[Team.Faction] = [Team.Faction.BLUE, Team.Faction.RED]

## False in tests: the way back to the main menu is only reported.
var navigate: bool = true
var def: DuelDef = DUEL
## Own network addresses instead of the real ones (tests, tools).
var fixed_addresses: PackedStringArray = PackedStringArray()
var link: DuelLink
var game: DuelGame
var hud: DuelHud
var page: Page = Page.HOME
## Reason shown on the error page (tests).
var error_reason: StringName = &""

var _controls: DuelControls
## Phones show smaller frames and texts.
var _compact: bool:
	get:
		return UiScreenTheme.is_compact(get_viewport_rect().size)
var _touch_controls: TouchControls
## Mouse of a flight on a computer.
var _pointer: FlightPointer
var _camera_hands: CameraHands
var _root: Control
var _host_list: VBoxContainer
var _lobby_status: Label
var _ready_button: Button
var _code_entry: CodeEntry
var _was_host: bool = false
var _home_body: Label
var _room_body: Label
var _room_code: Label
## Map scene that loads in the background after the handshake; "" = none.
var _loading_map: String = ""

@onready var _background: TextureRect = %Background
@onready var _pages: CanvasLayer = %Pages


func _ready() -> void:
	InputActions.install()
	Music.play_menu()
	var options: int = 0
	if Settings.get_value(&"controls", &"aim_assist"):
		options |= NetMessage.Hello.OPTION_AIM_ASSIST
	if Settings.get_value(&"controls", &"auto_fire"):
		options |= NetMessage.Hello.OPTION_AUTO_FIRE
	if FlightAssist.pulls_up():
		options |= NetMessage.Hello.OPTION_GROUND_ASSIST
	link = DuelLink.new(DuelIdentity.hello(def, DuelIdentity.random_call_sign(), options))
	link.accepted.connect(_on_accepted)
	link.ended.connect(show_error)
	link.hosts_changed.connect(_refresh_hosts)
	link.room_opened.connect(_on_room_opened)
	show_home()


func _exit_tree() -> void:
	link.stop()


func _physics_process(_delta: float) -> void:
	link.poll()
	_poll_map()


func _input(event: InputEvent) -> void:
	InputDevice.observe(event)


func _switch_view() -> void:
	FlightView.switch_from(game.camera_rig.view)


func _unhandled_input(event: InputEvent) -> void:
	if page == Page.PLAYING and event.is_action_pressed(InputActions.VIEW):
		get_viewport().set_input_as_handled()
		_switch_view()
		return
	# In flight the gamepad's cancel button is a weapon button; only Pause opens the menu there.
	if event.is_action_pressed(InputActions.PAUSE if page == Page.PLAYING else &"ui_cancel"):
		get_viewport().set_input_as_handled()
		go_back()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_GO_BACK_REQUEST:
			if is_inside_tree():
				go_back()
		NOTIFICATION_APPLICATION_PAUSED:
			# The system stops the process soon: tell the peer now instead of letting it wait.
			if page == Page.JOIN or page == Page.CODE:
				show_home()
			elif page != Page.HOME and page != Page.ERROR:
				link.stop(NetSession.REASON_BACKGROUND)
				show_error(REASON_OWN_BACKGROUND)


## Back key, Escape, gamepad B and the Android back gesture.
func go_back() -> void:
	match page:
		Page.HOME:
			navigation_requested.emit(MAIN_MENU)
			if navigate:
				SceneRouter.goto(MAIN_MENU)
		Page.CONNECTING:
			show_join()
		Page.CODE:
			if is_online():
				show_home()
			else:
				show_join()
		Page.PLAYING:
			_show_leave_question()
		Page.LEAVE:
			_resume()
		_:
			show_home()


## The player chose internet play and this build offers it.
func is_online() -> bool:
	return link.is_internet_available() and Settings.get_value(&"multiplayer", &"link") == LINK_INTERNET


# --- Pages ---


func show_home() -> void:
	_drop_game()
	link.stop()
	var content: VBoxContainer = _page_column()
	_home_body = _text("")
	content.add_child(_box(_home_body))
	_refresh_home_body()
	# The call-sign plate sits on the lower edge of the connection box.
	var group: VBoxContainer = VBoxContainer.new()
	group.theme_type_variation = UiScreenTheme.small(UiWindowTheme.OVERLAP, _compact)
	var link_row: DuelChoiceRow = _link_row()
	var links: PanelContainer = _box(link_row, true)
	links.custom_minimum_size.y = COMPACT_LINK_BOX_HEIGHT if _compact else LINK_BOX_HEIGHT
	link_row.size_flags_vertical = Control.SIZE_SHRINK_BEGIN if _compact else Control.SIZE_SHRINK_CENTER
	group.add_child(links)
	group.add_child(_call_sign_plate())
	content.add_child(group)
	var host_button: Button = _action("MP_HOST", show_setup, UiWindowTheme.HOST_BUTTON, "icon_host")
	var join_button: Button = _action("MP_JOIN", show_join, UiWindowTheme.GOLD_BUTTON, "icon_join")
	_show(Page.HOME, "MENU_MULTIPLAYER", content, [host_button, join_button, _back_button("UI_BACK")])


## The host chooses for both players; the choice is kept for the next game.
func show_setup() -> void:
	_drop_game()
	link.stop()
	var content: VBoxContainer = _page_column()
	# A phone gives the height of the explanation to the pictures of the maps.
	if not _compact:
		content.add_child(_box(_text("MP_SETUP_BODY")))
	var sides: DuelChoiceRow = DuelChoiceRow.new("TEAM_SIDE", "icon_callsign", _compact)
	for side: Team.Faction in SIDES:
		var icon: Texture2D = IconSet.unit_icon(&"fighter", side == Team.Faction.BLUE)
		sides.add(Team.name_key(side), icon, side == chosen_side(), _choose_side.bind(side))
	content.add_child(_box(sides, true))
	var maps: DuelChoiceRow = DuelChoiceRow.new("DOGFIGHT_MAP", "icon_globe", _compact)
	for i: int in def.maps.size():
		maps.add_picture(def.maps[i].name_key, def.maps[i].picture, i == chosen_map(), _choose_map.bind(i))
	content.add_child(_box(maps, true))
	var open_button: Button = _action("MP_CREATE", show_hosting, UiWindowTheme.HOST_BUTTON, "icon_host")
	_show(Page.SETUP, "MP_SETUP_TITLE", content, [open_button, _back_button("UI_BACK")])


func chosen_side() -> Team.Faction:
	return Team.side_of(str(Settings.get_value(&"multiplayer", &"side")))


## Index in `def.maps`; an id that is gone falls back to the first map.
func chosen_map() -> int:
	var id: String = str(Settings.get_value(&"multiplayer", &"map"))
	for i: int in def.maps.size():
		if String(def.maps[i].id) == id:
			return i
	return 0


func _choose_side(side: Team.Faction) -> void:
	UiSounds.play(UiSounds.CONFIRM)
	Settings.set_value(&"multiplayer", &"side", StringName(Team.name_of(side)))


func _choose_map(index: int) -> void:
	UiSounds.play(UiSounds.CONFIRM)
	Settings.set_value(&"multiplayer", &"map", def.maps[index].id)


func show_hosting() -> void:
	_prepare(true)
	link.guest_team = Team.opponent(chosen_side())
	link.map_index = chosen_map()
	var problem: StringName = link.host_online() if is_online() else link.host()
	if problem != &"":
		show_error(problem)
		return
	if is_online():
		_show_room()
		return
	var content: VBoxContainer = _page_column()
	content.add_child(_box(_text("MP_HOST_BODY")))
	content.add_child(_call_sign_plate())
	var codes: PackedStringArray = link.codes()
	var column: VBoxContainer = UiKit.vbox(UiScreenTheme.TIGHT_COLUMN)
	for code: String in codes:
		column.add_child(_code_label(code, codes.size() > 1))
	content.add_child(_code_display("MP_GAME_CODE", column))
	_show(Page.HOSTING, "MP_HOST_TITLE", content, [_cancel_button()], "MP_AWAITING")


## The code arrives a moment later, with `_on_room_opened()`.
func _show_room() -> void:
	_room_body = _text("MP_ROOM_OPENING")
	_room_code = _code_label("", false)
	var content: VBoxContainer = _page_column()
	content.add_child(_box(_room_body))
	content.add_child(_call_sign_plate())
	content.add_child(_code_display("MP_ROOM_CODE", _room_code))
	_show(Page.HOSTING, "MP_HOST_TITLE", content, [_cancel_button()], "MP_AWAITING")


func show_join() -> void:
	_prepare(false)
	if is_online():
		show_code()
		return
	var problem: StringName = link.search()
	if problem != &"":
		show_error(problem)
		return
	var content: VBoxContainer = _page_column()
	_host_list = UiKit.vbox()
	content.add_child(_host_list)
	var hints: VBoxContainer = UiKit.vbox()
	hints.alignment = BoxContainer.ALIGNMENT_CENTER
	hints.add_child(_text("MP_JOIN_HINT"))
	if OS.has_feature("ios"):
		hints.add_child(_text("MP_HINT_IOS"))
	content.add_child(_box(hints))
	var code_button: Button = _action("MP_ENTER_CODE", show_code, UiWindowTheme.GOLD_BUTTON, "icon_network")
	_show(Page.JOIN, "MP_JOIN_TITLE", content, [code_button, _back_button("UI_BACK")], "MP_SEARCHING")
	_refresh_hosts()


func show_code() -> void:
	link.stop()
	_code_entry = CodeEntry.new(is_online(), get_viewport_rect().size)
	var connect_button: Button = _action("MP_CONNECT", _join_by_code, UiWindowTheme.CONNECT_BUTTON, "icon_network")
	connect_button.disabled = true
	_code_entry.code_changed.connect(
		func(code: String) -> void:
			connect_button.disabled = code == ""
			if code != "":
				connect_button.grab_focus()
	)
	var title: String = "MP_ROOM_CODE_TITLE" if is_online() else "MP_GAME_CODE_TITLE"
	_show(Page.CODE, title, _code_entry, [connect_button, _back_button("UI_BACK")])
	_code_entry.focus_first()


func connect_to(address: String, port: int) -> void:
	_show_connecting(link.join(address, port), "MP_CONNECTING_BODY")


func enter_room(code: String) -> void:
	_show_connecting(link.join_online(code), "MP_CONNECTING_ONLINE")


func _show_connecting(problem: StringName, body: String) -> void:
	if problem != &"":
		show_error(problem)
		return
	_show(Page.CONNECTING, "MP_CONNECTING", _text_page(body), [_cancel_button()], "MP_AWAITING")


## Every end of a session leads here, with a way to try again and a way back.
func show_error(reason: StringName) -> void:
	error_reason = reason
	_drop_game()
	link.stop()
	var key: StringName = ERROR_KEYS.get(reason, &"MP_ERR_LOST")
	if key == &"MP_ERR_LOST" and is_online():
		key = &"MP_ERR_LOST_ONLINE"
	if reason == NetSession.REASON_VERSION:
		key = &"MP_ERR_VERSION"
		if link.last_peer_version >= 0:
			var is_older: bool = link.last_peer_version > NetCodec.version()
			key = &"MP_ERR_VERSION_OWN" if is_older else &"MP_ERR_VERSION_PEER"
	var content: VBoxContainer = _text_page(key)
	if OS.has_feature("ios") and reason == EnetTransport.REASON_UNREACHABLE:
		content.add_child(_box(_text("MP_HINT_IOS")))
	var join_key: String = "MP_ENTER_CODE" if is_online() else "MP_JOIN_AGAIN"
	var again: Button = _primary("MP_HOST_AGAIN", show_hosting) if _was_host else _primary(join_key, show_join)
	UiSounds.play(UiSounds.ERROR)
	_show(Page.ERROR, "MP_ERROR_TITLE", content, [again, _back_button("UI_BACK")])


func _show_lobby() -> void:
	var content: VBoxContainer = _page_column()
	var minutes: int = roundi(def.time_limit / 60.0)
	var choice: Array[String] = [tr(def.map(game.session.map_index).name_key), tr(Team.name_key(game.local_team()))]
	content.add_child(_box(_text(tr("MP_LOBBY_CHOICE") % choice + "\n" + tr("MP_RULES") % [def.score_limit, minutes])))
	_add_ready_line(content)
	_show(Page.LOBBY, "MP_LOBBY_TITLE", content, [_ready_button, _back_button("MP_LEAVE")])
	_refresh_ready()


func _show_result(winner: Team.Faction) -> void:
	var title: String = "MP_DRAW"
	if winner != Team.Faction.NEUTRAL:
		var won: bool = winner == game.local_team()
		title = "MP_VICTORY" if won else "MP_DEFEAT"
		Music.play_stinger(won)
	var content: VBoxContainer = _page_column()
	content.add_child(_code_display("MP_SCORE", _code_label(hud.score_text(), true)))
	_add_ready_line(content)
	_ready_button.text = "MP_REMATCH"
	_set_controls(false)
	hud.hide()
	_show(Page.RESULT, title, content, [_ready_button, _back_button("MP_LEAVE")])
	_refresh_ready()


func _show_leave_question() -> void:
	_set_controls(false)
	var resume: Button = _primary("PAUSE_RESUME", _resume)
	_show(
		Page.LEAVE,
		"MP_LEAVE_TITLE",
		_text_page("MP_LEAVE_BODY"),
		[resume, _action("MP_LEAVE", show_home, UiWindowTheme.BACK_BUTTON)]
	)


func _resume() -> void:
	_clear_page()
	_set_page(Page.PLAYING)
	_set_controls(true)


# --- Session ---


## Both sides know the map now. It loads in the background, so that the link stays alive; until then
## the waiting page stays.
func _on_accepted() -> void:
	_loading_map = def.map(link.session.map_index).scene_path()
	if ResourceLoader.load_threaded_request(_loading_map, "PackedScene") != OK:
		_loading_map = ""
		link.stop()
		show_error(NetSession.REASON_CONTENT)


func _poll_map() -> void:
	if _loading_map == "":
		return
	if ResourceLoader.load_threaded_get_status(_loading_map) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	# Also collects a load whose session has ended meanwhile.
	var scene: PackedScene = ResourceLoader.load_threaded_get(_loading_map) as PackedScene
	_loading_map = ""
	if link.session == null or link.session.state != NetSession.State.LOADING:
		return
	if scene == null:
		link.stop()
		show_error(NetSession.REASON_CONTENT)
		return
	_open_lobby()


func _open_lobby() -> void:
	link.is_session_driven = true
	_controls = DuelControls.new(DeviceInputSource.new())
	game = DuelGame.new(link.session, def, _controls)
	game.match_started.connect(_on_match_started)
	game.match_ended.connect(_show_result)
	link.session.readiness_changed.connect(_refresh_ready)
	add_child(game)
	_show_lobby()


func _on_room_opened(code: String) -> void:
	if page == Page.HOSTING and is_online():
		_room_body.text = "MP_ROOM_BODY"
		_room_code.text = RoomCode.format(code)


func _on_match_started() -> void:
	if hud != null:
		hud.queue_free()
	hud = DuelHud.new(game)
	add_child(hud)
	Music.play_mission(null)
	_resume()


func _drop_game() -> void:
	_set_controls(false)
	if hud != null:
		hud.queue_free()
		hud = null
	if game != null:
		game.hide()
		game.queue_free()
		game = null
		Music.play_menu()


## The on-screen controls exist only while the player flies: they would take touches from the pages.
func _set_controls(active: bool) -> void:
	if _touch_controls != null:
		if hud != null:
			hud.set_touch_controls(null)
		_touch_controls.queue_free()
		_touch_controls = null
	if _pointer != null:
		_pointer.queue_free()
		_pointer.is_flying = false
		_pointer = null
	if _camera_hands != null:
		_camera_hands.queue_free()
		_camera_hands = null
	if _controls == null:
		return
	_controls.enabled = active
	if not active:
		return
	if not TouchControls.touch_mode_requested():
		var flown: Callable = func() -> InputSource: return _controls.inner
		_pointer = FlightPointer.new(flown)
		hud.pilot_hud.switches.source = flown
		hud.add_child(_pointer)
		if SlimBuild.has_new_flight():
			_camera_hands = CameraHands.new(func() -> CameraRig: return game.camera_rig if game != null else null)
			hud.add_child(_camera_hands)
	else:
		_touch_controls = TouchControls.new()
		_touch_controls.aircraft = game.local_aircraft()
		_touch_controls.emulate_with_mouse = not DisplayServer.is_touchscreen_available()
		_controls.replace(HybridInputSource.new(_touch_controls.state))
		hud.add_child(_touch_controls)
		hud.move_child(_touch_controls, 0)
		_touch_controls.pause_requested.connect(go_back)
		_touch_controls.view_requested.connect(_switch_view)
		hud.set_touch_controls(_touch_controls)


func _prepare(as_host: bool) -> void:
	_was_host = as_host
	_drop_game()
	if link.is_open():
		link.stop()
	if fixed_addresses.is_empty():
		link.refresh_addresses()
	else:
		link.own_addresses = fixed_addresses


func _join_by_code() -> void:
	if _code_entry.is_room_code:
		if _code_entry.code() != "":
			enter_room(_code_entry.code())
		return
	var target: Dictionary[String, Variant] = LanAddress.decode(_code_entry.code())
	if target.is_empty():
		return
	var address: String = target["address"]
	var port: int = target["port"]
	connect_to(address, port)


func _press_ready() -> void:
	game.set_ready()


# --- Page content ---


func _refresh_hosts() -> void:
	if page != Page.JOIN:
		return
	var focused: Control = get_viewport().gui_get_focus_owner()
	var focused_address: String = focused.name if focused != null and focused.get_parent() == _host_list else ""
	for child: Node in _host_list.get_children():
		_host_list.remove_child(child)
		child.queue_free()
	var hosts: Array[LanScanner.Host] = link.hosts()
	for host: LanScanner.Host in hosts:
		var join: Callable = connect_to.bind(host.address, host.info.game_port)
		var entry: Button = _action(_host_text(host.info), join, UiWindowTheme.LINK_BUTTON, "icon_antenna")
		entry.name = host.address.replace(".", "-")
		entry.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		entry.disabled = host.info.is_busy or not _is_same_game(host.info)
		_host_list.add_child(entry)
		if entry.name == focused_address and not entry.disabled:
			entry.grab_focus()
	if focused_address != "" and get_viewport().gui_get_focus_owner() == null:
		_focus_first(_root)


func _host_text(info: LanBeacon) -> String:
	var name_text: String = DuelIdentity.call_sign_name(info.call_sign)
	if not _is_same_game(info):
		return tr("MP_HOST_OTHER_VERSION") % name_text
	return tr("MP_HOST_BUSY") % name_text if info.is_busy else name_text


func _is_same_game(info: LanBeacon) -> bool:
	return (
		info.protocol_version == NetCodec.version()
		and info.build_id == link.hello.build_id
		and info.content_hash == link.hello.content_hash
	)


func _add_ready_line(content: VBoxContainer) -> void:
	_lobby_status = _text("")
	content.add_child(_box(_lobby_status))
	_ready_button = _primary("MP_READY", _press_ready)


func _refresh_ready() -> void:
	if game == null or (page != Page.LOBBY and page != Page.RESULT):
		return
	var peer: String = DuelIdentity.call_sign_name(game.session.peer_call_sign)
	var key: String = "MP_PEER_READY" if game.session.is_peer_ready() else "MP_PEER_NOT_READY"
	_lobby_status.text = tr(key) % peer
	if game.session.is_self_ready() and not _ready_button.disabled:
		_ready_button.text = "MP_WAITING"
		_ready_button.disabled = true
		_focus_first(_root)


func _page_column() -> VBoxContainer:
	var column: VBoxContainer = UiKit.vbox(UiScreenTheme.small(UiWindowTheme.PAGE, _compact))
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	return column


func _text_page(key: String) -> VBoxContainer:
	var content: VBoxContainer = _page_column()
	content.add_child(_box(_text(key)))
	return content


## Bracketed box; it takes the free height of the page unless it is `fixed`.
func _box(content: Control, fixed: bool = false) -> PanelContainer:
	var panel: PanelContainer = _panel(UiWindowTheme.BOX)
	if not fixed:
		panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		panel.custom_minimum_size.y = 0.0 if _compact else TEXT_BOX_HEIGHT
	panel.add_child(content)
	return panel


func _panel(variation: StringName) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.theme_type_variation = UiScreenTheme.small(variation, _compact)
	panel.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return panel


func _text(text: String) -> Label:
	var label: Label = UiScreenTheme.label(text, UiScreenTheme.small(UiWindowTheme.TEXT, _compact))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


## Small riveted plate with the player's own call sign in gold.
func _call_sign_plate() -> PanelContainer:
	var plate: PanelContainer = _panel(UiWindowTheme.NAMEPLATE)
	plate.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var row: HBoxContainer = UiKit.hbox(UiScreenTheme.ROW)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	plate.add_child(row)
	row.add_child(_icon("icon_callsign"))
	var parts: PackedStringArray = tr("MP_CALL_SIGN").split("%s")
	var texts: Array[Label] = [
		UiKit.label(parts[0].strip_edges(), UiScreenTheme.small(UiWindowTheme.PLATE, _compact)),
		UiKit.label(
			DuelIdentity.call_sign_name(link.hello.call_sign), UiScreenTheme.small(UiWindowTheme.PLATE_NAME, _compact)
		),
	]
	for label: Label in texts:
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		row.add_child(label)
	return plate


func _icon(art: String) -> TextureRect:
	var texture: Texture2D = UiScreenTheme.picture(art)
	var scaling: float = UiWindowTheme.COMPACT_SCALE if _compact else UiWindowTheme.SCALE
	return UiScreenTheme.image(texture, texture.get_size() * scaling)


func _code_label(code: String, small: bool) -> Label:
	var variation: StringName = UiWindowTheme.CODE_SMALL if small else UiWindowTheme.CODE
	var label: Label = UiKit.label(code, UiScreenTheme.small(variation, _compact))
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


## Cyan display with a caption and the code between glowing brackets.
func _code_display(caption: String, code: Control) -> PanelContainer:
	var display: PanelContainer = _panel(UiWindowTheme.DISPLAY)
	var row: HBoxContainer = UiKit.hbox(UiScreenTheme.ROW)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	display.add_child(row)
	var brackets: PanelContainer = _panel(UiWindowTheme.CODE_BRACKETS)
	brackets.theme_type_variation = UiWindowTheme.CODE_BRACKETS
	var column: VBoxContainer = VBoxContainer.new()
	column.theme_type_variation = UiScreenTheme.TIGHT_COLUMN
	brackets.add_child(column)
	var heading: Label = UiKit.label(caption, UiScreenTheme.small(UiWindowTheme.CODE_CAPTION, _compact))
	heading.uppercase = true
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(heading)
	column.add_child(code)
	for side: int in 2:
		var arc: TextureRect = _icon("icon_display_arc")
		arc.flip_h = side == 1
		row.add_child(arc)
	row.add_child(brackets)
	row.move_child(brackets, 1)
	return display


func _link_row() -> DuelChoiceRow:
	var row: DuelChoiceRow = DuelChoiceRow.new("MP_CONNECTION", "icon_antenna", _compact)
	var has_choice: bool = link.is_internet_available()
	var current: StringName = LINK_INTERNET if is_online() else LINK_WIFI
	for kind: StringName in LINK_KEYS:
		var icon: Texture2D = UiScreenTheme.picture(LINK_ICONS[kind])
		var choice: Button = row.add(LINK_KEYS[kind], icon, kind == current, _choose_link.bind(kind))
		choice.disabled = kind != LINK_WIFI and not (kind == LINK_INTERNET and has_choice)
		# With one possible choice there is nothing to reach with a gamepad.
		choice.focus_mode = Control.FOCUS_ALL if has_choice and not choice.disabled else Control.FOCUS_NONE
	return row


func _choose_link(kind: StringName) -> void:
	UiSounds.play(UiSounds.CONFIRM)
	Settings.set_value(&"multiplayer", &"link", kind)
	_refresh_home_body()


## The internet text also says who sees the player's IP address, before anything connects (docs/12 §6).
func _refresh_home_body() -> void:
	_home_body.text = "MP_HOME_BODY_ONLINE" if is_online() else "MP_HOME_BODY"


func _action(
	text: String, on_pressed: Callable, variation: StringName, art: String = "", sound: StringName = UiSounds.TAP
) -> Button:
	var button: Button = UiKit.button(text, on_pressed, sound)
	button.theme_type_variation = variation
	button.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if art != "":
		button.icon = UiScreenTheme.picture(art)
	return button


func _primary(key: String, on_pressed: Callable) -> Button:
	return _action(key, on_pressed, UiWindowTheme.GOLD_BUTTON)


func _back_button(key: String) -> Button:
	return _action(key, go_back, UiWindowTheme.BACK_BUTTON, "icon_back", UiSounds.BACK)


func _cancel_button() -> Button:
	return _action("PAUSE_CANCEL", go_back, UiWindowTheme.CANCEL_BUTTON, "icon_undo", UiSounds.BACK)


## Replaces the page. A `status` puts the page into the tall window with the waiting plate. The background
## hides the 3D world in menus; over a duel it is only dimmed.
func _show(next: Page, title: String, content: Control, buttons: Array[Button], status: String = "") -> void:
	_clear_page()
	var over_match: bool = next == Page.LEAVE or next == Page.RESULT
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pages.add_child(_root)
	if over_match:
		var backdrop: ColorRect = ColorRect.new()
		backdrop.color = UiTheme.BACKDROP
		backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
		_root.add_child(backdrop)
	var style: MenuWindow.Style = MenuWindow.Style.FOOTER
	if status != "":
		style = MenuWindow.Style.TALL
	elif next == Page.CODE:
		style = MenuWindow.Style.OPEN
	var window: MenuWindow = MenuWindow.new(style, _compact)
	window.set_title(title)
	if status != "":
		window.set_status(status)
	window.set_content(content)
	for button: Button in buttons:
		button.custom_minimum_size = Vector2(0.0, UiKit.TOUCH_TARGET if _compact else ACTION_HEIGHT)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		window.actions.add_child(button)
	if buttons.size() == 1:
		buttons[0].custom_minimum_size.x = SINGLE_ACTION_WIDTH
		buttons[0].size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	elif buttons.size() == 2:
		# Two buttons stand at the ends of the row.
		var middle: Control = Control.new()
		middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		window.actions.add_child(middle)
		window.actions.move_child(middle, 1)
	_root.add_child(window)
	_set_page(next)
	_focus_first(window.actions)


func _clear_page() -> void:
	if _root != null:
		_root.queue_free()
		_root.hide()
		_root = null


func _set_page(next: Page) -> void:
	page = next
	_background.visible = next != Page.PLAYING and next != Page.LEAVE and next != Page.RESULT
	page_changed.emit(next)


## Focus for keyboard and gamepad: the first button that can be pressed.
func _focus_first(root: Node) -> void:
	for node: Node in root.find_children("*", "Button", true, false):
		var button: Button = node as Button
		if not button.disabled and button.focus_mode == Control.FOCUS_ALL:
			# The ring appears with the first key press or gamepad button.
			button.grab_focus(true)
			return
