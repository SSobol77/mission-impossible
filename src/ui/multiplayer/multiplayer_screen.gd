# SPDX-License-Identifier: GPL-2.0-only
## Multiplayer screens (M9-06): host, join, address code, lobby, duel, result and every failure of
## docs/12-multiplayer.md §5. One page at a time; the duel runs in a DuelGame child under the pages.
##
## Sockets are open only while this screen needs them: hosting, searching, or a session. A network
## match cannot pause, so the menu over a running duel only takes the controls away.
class_name MultiplayerScreen
extends Control

## Emitted before the scene change (tests follow the flow through it).
signal navigation_requested(path: String)
signal page_changed(page: Page)

enum Page { HOME, HOSTING, JOIN, CODE, CONNECTING, LOBBY, PLAYING, LEAVE, RESULT, ERROR }

const PATH: String = "res://src/ui/multiplayer/multiplayer.tscn"
const MAIN_MENU: String = "res://src/ui/main_menu/main_menu.tscn"
const DUEL: DuelDef = preload("res://content/multiplayer/duel.tres")
## This side sent the app to the background, which ends a duel.
const REASON_OWN_BACKGROUND: StringName = &"own_background"
const PAGE_WIDTH: float = 1000.0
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
const LINK_WIFI: StringName = &"wifi"
const LINK_INTERNET: StringName = &"internet"
## Connection types in the order of the buttons (docs/12 §2.4). Bluetooth is shown but cannot be chosen
## until M9-11 (user, 2026-12-23).
const LINK_KEYS: Dictionary[StringName, String] = {
	LINK_WIFI: "MP_LINK_WIFI",
	LINK_INTERNET: "MP_LINK_INTERNET",
	&"bluetooth": "MP_LINK_BLUETOOTH",
}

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
var _touch_controls: TouchControls
var _root: Control
var _host_list: VBoxContainer
var _lobby_status: Label
var _ready_button: Button
var _code_entry: CodeEntry
var _was_host: bool = false
var _home_body: Label
var _room_body: Label
var _room_code: Label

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


func _input(event: InputEvent) -> void:
	InputDevice.observe(event)


func _unhandled_input(event: InputEvent) -> void:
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
	var content: VBoxContainer = UiKit.vbox()
	_home_body = _text("")
	content.add_child(_home_body)
	_refresh_home_body()
	content.add_child(_link_row())
	content.add_child(_text(tr("MP_CALL_SIGN") % DuelIdentity.call_sign_name(link.hello.call_sign)))
	_show(
		Page.HOME,
		"MENU_MULTIPLAYER",
		content,
		[UiKit.button("MP_HOST", show_hosting), UiKit.button("MP_JOIN", show_join), _back_button("UI_BACK")]
	)


func show_hosting() -> void:
	_prepare(true)
	var problem: StringName = link.host_online() if is_online() else link.host()
	if problem != &"":
		show_error(problem)
		return
	if is_online():
		_show_room()
		return
	var content: VBoxContainer = _text_page("MP_HOST_BODY")
	content.add_child(_text(tr("MP_CALL_SIGN") % DuelIdentity.call_sign_name(link.hello.call_sign)))
	for code: String in link.codes():
		content.add_child(_code_label(code))
	_show(Page.HOSTING, "MP_HOST_TITLE", content, [_back_button("PAUSE_CANCEL")])


## The code arrives a moment later, with `_on_room_opened()`.
func _show_room() -> void:
	_room_body = _text("MP_ROOM_OPENING")
	_room_code = _code_label("")
	var content: VBoxContainer = UiKit.vbox()
	content.add_child(_room_body)
	content.add_child(_room_code)
	_show(Page.HOSTING, "MP_HOST_TITLE", content, [_back_button("PAUSE_CANCEL")])


func show_join() -> void:
	_prepare(false)
	if is_online():
		show_code()
		return
	var problem: StringName = link.search()
	if problem != &"":
		show_error(problem)
		return
	var content: VBoxContainer = UiKit.vbox()
	_host_list = UiKit.vbox()
	content.add_child(_host_list)
	content.add_child(_text("MP_JOIN_HINT"))
	if OS.has_feature("ios"):
		content.add_child(_text("MP_HINT_IOS"))
	_show(Page.JOIN, "MP_JOIN_TITLE", content, [UiKit.button("MP_ENTER_CODE", show_code), _back_button("UI_BACK")])
	_refresh_hosts()


func show_code() -> void:
	link.stop()
	_code_entry = CodeEntry.new(is_online())
	var connect_button: Button = UiKit.button("MP_CONNECT", _join_by_code)
	connect_button.disabled = true
	_code_entry.code_changed.connect(
		func(code: String) -> void:
			connect_button.disabled = code == ""
			if code != "":
				connect_button.grab_focus()
	)
	_show(Page.CODE, "", _code_entry, [connect_button, _back_button("UI_BACK")])
	_code_entry.focus_first()


func connect_to(address: String, port: int) -> void:
	_show_connecting(link.join(address, port), "MP_CONNECTING_BODY")


func enter_room(code: String) -> void:
	_show_connecting(link.join_online(code), "MP_CONNECTING_ONLINE")


func _show_connecting(problem: StringName, body: String) -> void:
	if problem != &"":
		show_error(problem)
		return
	_show(Page.CONNECTING, "MP_CONNECTING", _text_page(body), [_back_button("PAUSE_CANCEL")])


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
			var is_older: bool = link.last_peer_version > NetCodec.PROTOCOL_VERSION
			key = &"MP_ERR_VERSION_OWN" if is_older else &"MP_ERR_VERSION_PEER"
	var content: VBoxContainer = _text_page(key)
	if OS.has_feature("ios") and reason == EnetTransport.REASON_UNREACHABLE:
		content.add_child(_text("MP_HINT_IOS"))
	var join_key: String = "MP_ENTER_CODE" if is_online() else "MP_JOIN_AGAIN"
	var again: Button = UiKit.button("MP_HOST_AGAIN", show_hosting) if _was_host else UiKit.button(join_key, show_join)
	UiSounds.play(UiSounds.ERROR)
	_show(Page.ERROR, "MP_ERROR_TITLE", content, [again, _back_button("UI_BACK")])


func _show_lobby() -> void:
	var content: VBoxContainer = UiKit.vbox()
	var minutes: int = roundi(def.time_limit / 60.0)
	content.add_child(_text(tr("MP_RULES") % [def.score_limit, minutes]))
	_add_ready_line(content)
	_show(Page.LOBBY, "MP_LOBBY_TITLE", content, [_ready_button, _back_button("MP_LEAVE")])
	_refresh_ready()


func _show_result(winner: Team.Faction) -> void:
	var title: String = "MP_DRAW"
	if winner != Team.Faction.NEUTRAL:
		var won: bool = winner == game.local_team()
		title = "MP_VICTORY" if won else "MP_DEFEAT"
		Music.play_stinger(won)
	var content: VBoxContainer = UiKit.vbox()
	var score: Label = UiKit.label(hud.score_text(), UiTheme.HEADING)
	score.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(score)
	_add_ready_line(content)
	_ready_button.text = "MP_REMATCH"
	_set_controls(false)
	hud.hide()
	_show(Page.RESULT, title, content, [_ready_button, _back_button("MP_LEAVE")])
	_refresh_ready()


func _show_leave_question() -> void:
	_set_controls(false)
	var resume: Button = UiKit.button("PAUSE_RESUME", _resume)
	_show(Page.LEAVE, "MP_LEAVE_TITLE", _text_page("MP_LEAVE_BODY"), [resume, UiKit.button("MP_LEAVE", show_home)])


func _resume() -> void:
	_clear_page()
	_set_page(Page.PLAYING)
	_set_controls(true)


# --- Session ---


func _on_accepted() -> void:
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
	if _controls == null:
		return
	_controls.enabled = active
	if not active or not TouchControls.touch_mode_requested():
		return
	_touch_controls = TouchControls.new()
	_touch_controls.emulate_with_mouse = not DisplayServer.is_touchscreen_available()
	hud.add_child(_touch_controls)
	_touch_controls.pause_requested.connect(go_back)
	_controls.replace(HybridInputSource.new(_touch_controls.state))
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
	if hosts.is_empty():
		_host_list.add_child(_text("MP_SEARCHING"))
	for host: LanScanner.Host in hosts:
		var entry: Button = UiKit.button(_host_text(host.info), connect_to.bind(host.address, host.info.game_port))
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
		info.protocol_version == NetCodec.PROTOCOL_VERSION
		and info.build_id == link.hello.build_id
		and info.content_hash == link.hello.content_hash
	)


func _add_ready_line(content: VBoxContainer) -> void:
	_lobby_status = _text("")
	content.add_child(_lobby_status)
	_ready_button = UiKit.button("MP_READY", _press_ready)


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


func _text_page(key: String) -> VBoxContainer:
	var content: VBoxContainer = UiKit.vbox()
	content.add_child(_text(key))
	return content


func _text(text: String) -> Label:
	var label: Label = UiKit.label(text)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


func _code_label(code: String) -> Label:
	var label: Label = UiKit.label(code, UiTheme.TITLE)
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


func _link_row() -> HBoxContainer:
	var row: HBoxContainer = UiKit.hbox()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var caption: Label = UiKit.label("MP_CONNECTION")
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(caption)
	var group: ButtonGroup = ButtonGroup.new()
	var has_choice: bool = link.is_internet_available()
	for kind: StringName in LINK_KEYS:
		var choice: Button = Button.new()
		choice.name = LINK_KEYS[kind]
		choice.text = LINK_KEYS[kind]
		choice.custom_minimum_size = Vector2(UiKit.MIN_BUTTON.x / 2.0, UiKit.TOUCH_TARGET)
		choice.toggle_mode = true
		choice.button_group = group
		choice.button_pressed = kind == (LINK_INTERNET if is_online() else LINK_WIFI)
		choice.disabled = kind != LINK_WIFI and not (kind == LINK_INTERNET and has_choice)
		# With one possible choice there is nothing to reach with a gamepad.
		choice.focus_mode = Control.FOCUS_ALL if has_choice and not choice.disabled else Control.FOCUS_NONE
		choice.pressed.connect(_choose_link.bind(kind))
		row.add_child(choice)
	return row


func _choose_link(kind: StringName) -> void:
	UiSounds.play(UiSounds.CONFIRM)
	Settings.set_value(&"multiplayer", &"link", kind)
	_refresh_home_body()


## The internet text also says who sees the player's IP address, before anything connects (docs/12 §6).
func _refresh_home_body() -> void:
	_home_body.text = "MP_HOME_BODY_ONLINE" if is_online() else "MP_HOME_BODY"


func _back_button(key: String) -> Button:
	return UiKit.button(key, go_back, UiSounds.BACK)


## Replaces the page; `content` brings its own heading when `title` is empty.
## The background hides the 3D world in menus; over a duel it is only dimmed.
func _show(next: Page, title: String, content: Control, buttons: Array[Button]) -> void:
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
	var margin: SafeAreaMargin = SafeAreaMargin.new()
	_root.add_child(margin)
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size.x = PAGE_WIDTH
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	margin.add_child(panel)
	var body: VBoxContainer = UiKit.vbox()
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if title != "":
		var heading: Label = UiKit.label(title, UiTheme.HEADING)
		heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		body.add_child(heading)
	body.add_child(content)
	var row: HBoxContainer = UiKit.hbox()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	for button: Button in buttons:
		button.custom_minimum_size.x = 0.0
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(button)
	panel.add_child(UiKit.pinned_column(body, row))
	_set_page(next)
	_focus_first(row)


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
			button.grab_focus()
			return
