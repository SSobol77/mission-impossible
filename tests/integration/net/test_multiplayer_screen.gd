# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Multiplayer screens (M9-06): two screens in one process play over real sockets on the loopback
## address; every end of a session leads to a page with a next step (docs/12-multiplayer.md §5).
extends GdUnitTestSuite

const SCENE: PackedScene = preload("res://src/ui/multiplayer/multiplayer.tscn")
const LOOPBACK: PackedStringArray = ["127.0.0.1"]
const MAX_TICKS: int = 900

var _host: MultiplayerScreen
var _guest: MultiplayerScreen
var _service: ScriptedSignalService


func before_test() -> void:
	_host = _screen()
	_guest = _screen()


func after_test() -> void:
	for screen: MultiplayerScreen in [_host, _guest]:
		screen.link.stop()
	# Let the last packets out, so that the next test finds the ports free.
	for i: int in 10:
		_step()
	# Free at once: queued pages and duels must not outlive the test.
	for screen: MultiplayerScreen in [_host, _guest]:
		screen.free()
	if _service != null:
		_service.stop()
		_service = null
	Settings.set_value(&"multiplayer", &"link", MultiplayerScreen.LINK_WIFI)
	Settings.set_value(&"multiplayer", &"side", &"blue")
	Settings.set_value(&"multiplayer", &"map", &"border_fields")
	await get_tree().process_frame


func _screen() -> MultiplayerScreen:
	var screen: MultiplayerScreen = SCENE.instantiate()
	screen.navigate = false
	screen.fixed_addresses = LOOPBACK
	add_child(screen)
	screen.set_physics_process(false)
	return screen


func _step() -> void:
	if _service != null:
		_service.poll()
	for screen: MultiplayerScreen in [_host, _guest]:
		screen._physics_process(0.0)
	await get_tree().physics_frame


func _until(condition: Callable) -> bool:
	for i: int in MAX_TICKS:
		var reached: bool = condition.call()
		if reached:
			return true
		await _step()
	return false


func _reach(screen: MultiplayerScreen, page: MultiplayerScreen.Page) -> void:
	var reached: bool = await _until(func() -> bool: return screen.page == page)
	assert_bool(reached).override_failure_message("page %d not reached, still %d" % [page, screen.page]).is_true()


func _button(screen: MultiplayerScreen, key: String) -> Button:
	for node: Node in screen.find_children("*", "Button", true, false):
		var button: Button = node as Button
		if (button.text == key or String(button.name) == key) and button.is_visible_in_tree():
			return button
	return null


func _press(screen: MultiplayerScreen, key: String) -> void:
	var button: Button = _button(screen, key)
	assert_object(button).override_failure_message("no button %s" % key).is_not_null()
	assert_bool(button.disabled).is_false()
	button.pressed.emit()


func _host_and_join() -> void:
	_host.show_hosting()
	assert_int(_host.page).is_equal(MultiplayerScreen.Page.HOSTING)
	_guest.connect_to("127.0.0.1", EnetTransport.GAME_PORT)
	assert_int(_guest.page).is_equal(MultiplayerScreen.Page.CONNECTING)
	await _reach(_host, MultiplayerScreen.Page.LOBBY)
	await _reach(_guest, MultiplayerScreen.Page.LOBBY)


func _start_match() -> void:
	await _host_and_join()
	_press(_host, "MP_READY")
	assert_int(_host.page).is_equal(MultiplayerScreen.Page.LOBBY)
	_press(_guest, "MP_READY")
	await _reach(_host, MultiplayerScreen.Page.PLAYING)
	await _reach(_guest, MultiplayerScreen.Page.PLAYING)


func test_host_and_guest_play_a_match_and_a_rematch() -> void:
	var rules: DuelDef = MultiplayerScreen.DUEL.duplicate()
	rules.score_limit = 1
	_host.def = rules
	await _start_match()
	assert_bool(_host.game.is_playing() and _guest.game.is_playing()).is_true()
	var info: DamageInfo = DamageInfo.new(1000.0, DamageInfo.Type.BULLET, Team.Faction.BLUE, _host.game.world.blue)
	_host.game.world.red.health.apply_damage(info)
	await _reach(_host, MultiplayerScreen.Page.RESULT)
	await _reach(_guest, MultiplayerScreen.Page.RESULT)
	_press(_guest, "MP_REMATCH")
	_press(_host, "MP_REMATCH")
	await _reach(_host, MultiplayerScreen.Page.PLAYING)
	await _reach(_guest, MultiplayerScreen.Page.PLAYING)
	assert_int(_host.game.local_team()).is_equal(Team.Faction.BLUE)
	assert_bool(_host.hud.is_inside_tree()).is_true()


## M8-40: on a computer a duel has the instruments of the missions, never the controls of a touch screen.
func test_a_computer_flies_a_duel_with_its_own_instruments() -> void:
	await _start_match()
	var before: Variant = Settings.get_value(&"controls", &"flight_view")
	for view: StringName in [FlightView.ABOVE, FlightView.BEHIND]:
		Settings.set_value(&"controls", &"flight_view", view)
		await _step()
		assert_array(_host.find_children("*", "TouchControls", true, false)).is_empty()
		var hud: DuelHud = _host.hud
		var pilot: PilotHud = hud.pilot_hud
		for part: Control in [pilot.gauge, pilot.map, pilot.status, pilot.compass, pilot.horizon, pilot.altimeter]:
			assert_bool(part.is_visible_in_tree()).is_true()
		assert_bool(hud._radar.visible or hud._status.visible).is_false()
		assert_bool(hud.pilot_hud.compass_rect().intersects(hud._top.get_global_rect())).is_false()
		assert_bool(hud._indicators.edge_arrows).is_equal(view == FlightView.ABOVE)
		# M8-41: the weapon switch reaches the device behind the recording of the duel.
		var device: DeviceInputSource = _host._controls.inner
		device.arm(DeviceInputSource.Weapon.GUNS)
		pilot.switches.switch_weapon()
		assert_int(device.armed).is_not_equal(DeviceInputSource.Weapon.GUNS)
	Settings.set_value(&"controls", &"flight_view", before)


func test_host_chooses_side_and_map() -> void:
	_host.show_home()
	_press(_host, "MP_HOST")
	assert_int(_host.page).is_equal(MultiplayerScreen.Page.SETUP)
	assert_bool(_button(_host, "TEAM_BLUE").button_pressed).is_true()
	for map: SkirmishMapDef in _host.def.maps:
		var pictures: Array[Node] = _button(_host, map.name_key).find_children("*", "TextureRect", true, false)
		assert_int(pictures.size()).is_equal(1)
		assert_object((pictures[0] as TextureRect).texture).is_same(map.picture)
	_press(_host, "TEAM_RED")
	_press(_host, "MAP_DEATH_VALLEY")
	_press(_host, "MP_CREATE")
	assert_int(_host.page).is_equal(MultiplayerScreen.Page.HOSTING)
	_guest.connect_to("127.0.0.1", EnetTransport.GAME_PORT)
	await _reach(_host, MultiplayerScreen.Page.LOBBY)
	await _reach(_guest, MultiplayerScreen.Page.LOBBY)
	assert_int(_host.game.local_team()).is_equal(Team.Faction.RED)
	assert_int(_guest.game.local_team()).is_equal(Team.Faction.BLUE)
	assert_str(_guest.game.map.scene_file_path).contains("death_valley")
	_host.show_setup()
	assert_bool(_button(_host, "TEAM_RED").button_pressed).is_true()
	assert_bool(_button(_host, "MAP_DEATH_VALLEY").button_pressed).is_true()


func test_leaving_a_match_asks_first_and_tells_the_other_player() -> void:
	await _start_match()
	_guest.go_back()
	assert_int(_guest.page).is_equal(MultiplayerScreen.Page.LEAVE)
	assert_bool(_guest._controls.enabled).is_false()
	_guest.go_back()
	assert_int(_guest.page).is_equal(MultiplayerScreen.Page.PLAYING)
	assert_bool(_guest._controls.enabled).is_true()
	_guest.go_back()
	_press(_guest, "MP_LEAVE")
	assert_int(_guest.page).is_equal(MultiplayerScreen.Page.HOME)
	await _reach(_host, MultiplayerScreen.Page.ERROR)
	assert_str(_host.error_reason).is_equal(NetSession.REASON_QUIT)
	assert_object(_host.game).is_null()
	assert_object(_button(_host, "MP_HOST_AGAIN")).is_not_null()


func test_background_ends_the_duel_on_both_sides() -> void:
	await _start_match()
	_host.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	assert_int(_host.page).is_equal(MultiplayerScreen.Page.ERROR)
	assert_str(_host.error_reason).is_equal(MultiplayerScreen.REASON_OWN_BACKGROUND)
	await _reach(_guest, MultiplayerScreen.Page.ERROR)
	assert_str(_guest.error_reason).is_equal(NetSession.REASON_BACKGROUND)


func test_different_content_is_refused_with_an_explanation() -> void:
	_guest.link.hello.content_hash += 1
	_host.show_hosting()
	_guest.connect_to("127.0.0.1", EnetTransport.GAME_PORT)
	await _reach(_guest, MultiplayerScreen.Page.ERROR)
	assert_str(_guest.error_reason).is_equal(NetSession.REASON_CONTENT)


func test_nobody_at_the_address_ends_with_a_next_step() -> void:
	_guest.connect_to("127.0.0.1", EnetTransport.GAME_PORT + 3)
	await _reach(_guest, MultiplayerScreen.Page.ERROR)
	assert_str(_guest.error_reason).is_equal(EnetTransport.REASON_UNREACHABLE)
	assert_object(_button(_guest, "MP_JOIN_AGAIN")).is_not_null()


func test_join_page_lists_a_host_and_marks_other_versions() -> void:
	_host.show_hosting()
	_guest.show_join()
	assert_int(_guest.page).is_equal(MultiplayerScreen.Page.JOIN)
	var found: bool = await _until(func() -> bool: return not _guest.link.hosts().is_empty())
	assert_bool(found).is_true()
	var entry: Button = _guest._host_list.get_child(0) as Button
	assert_str(entry.text).is_equal(DuelIdentity.call_sign_name(_host.link.hello.call_sign))
	assert_bool(entry.disabled).is_false()
	_guest.link.hello.build_id += 1
	_guest._refresh_hosts()
	assert_bool((_guest._host_list.get_child(0) as Button).disabled).is_true()


func test_every_reason_has_its_own_text_and_two_ways_on() -> void:
	var reasons: Array[StringName] = MultiplayerScreen.ERROR_KEYS.keys()
	reasons.append(NetSession.REASON_VERSION)
	for reason: StringName in reasons:
		_guest.show_error(reason)
		assert_int(_guest.page).is_equal(MultiplayerScreen.Page.ERROR)
		var texts: Array[String] = []
		for node: Node in _guest._root.find_children("*", "Label", true, false):
			texts.append((node as Label).text)
		for text: String in texts:
			assert_str(tr(text)).is_not_equal(text)
		assert_object(_button(_guest, "MP_JOIN_AGAIN")).is_not_null()
		assert_object(_button(_guest, "UI_BACK")).is_not_null()
	_guest.link.last_peer_version = NetCodec.PROTOCOL_VERSION + 1
	_guest.show_error(NetSession.REASON_VERSION)
	assert_bool(_shows(_guest, "MP_ERR_VERSION_OWN")).is_true()


func _shows(screen: MultiplayerScreen, key: String) -> bool:
	for node: Node in screen._root.find_children("*", "Label", true, false):
		if (node as Label).text == key:
			return true
	return false


func test_back_leads_to_the_main_menu_and_closes_every_socket() -> void:
	var paths: Array[String] = []
	_host.navigation_requested.connect(paths.append)
	_host.show_hosting()
	assert_bool(_host.link.is_open()).is_true()
	_host.show_home()
	for i: int in 3:
		await _step()
	assert_bool(_host.link.is_open()).is_false()
	_host.go_back()
	assert_array(paths).is_equal([MultiplayerScreen.MAIN_MENU])


func test_wifi_is_chosen_and_bluetooth_is_inactive() -> void:
	_guest.show_home()
	var wifi: Button = _guest.find_child("MP_LINK_WIFI", true, false)
	var bluetooth: Button = _guest.find_child("MP_LINK_BLUETOOTH", true, false)
	assert_bool(wifi.button_pressed).is_true()
	assert_bool(bluetooth.disabled).is_true()
	assert_bool(bluetooth.button_pressed).is_false()


func _go_online() -> void:
	_service = ScriptedSignalService.new()
	assert_int(_service.start()).is_equal(OK)
	for screen: MultiplayerScreen in [_host, _guest]:
		screen.link.service_url = _service.url()
		screen.show_home()
	_press(_host, "MP_LINK_INTERNET")


func test_internet_is_offered_only_with_a_service() -> void:
	Settings.set_value(&"multiplayer", &"link", MultiplayerScreen.LINK_INTERNET)
	_guest.link.service_url = ""
	_guest.show_home()
	assert_bool(_button(_guest, "MP_LINK_INTERNET").disabled).is_true()
	assert_bool(_button(_guest, "MP_LINK_WIFI").button_pressed).is_true()
	assert_bool(_guest.is_online()).is_false()
	_go_online()
	assert_bool(_button(_guest, "MP_LINK_INTERNET").button_pressed).is_true()
	assert_str(_host._home_body.text).is_equal("MP_HOME_BODY_ONLINE")
	_press(_host, "MP_LINK_WIFI")
	assert_str(_host._home_body.text).is_equal("MP_HOME_BODY")
	assert_that(Settings.get_value(&"multiplayer", &"link")).is_equal(MultiplayerScreen.LINK_WIFI)


func test_internet_duel_by_room_code() -> void:
	_go_online()
	_press(_host, "MP_HOST")
	_press(_host, "MP_CREATE")
	assert_str(_host._room_body.text).is_equal("MP_ROOM_OPENING")
	assert_bool(await _until(func() -> bool: return _host._room_code.text != "")).is_true()
	assert_str(_host._room_code.text).is_equal("ABC-234")
	_press(_guest, "MP_JOIN")
	assert_int(_guest.page).is_equal(MultiplayerScreen.Page.CODE)
	for character: String in "abc23":
		_guest._code_entry.append_character(character)
	assert_bool(_button(_guest, "MP_CONNECT").disabled).is_true()
	_guest._code_entry.append_character("4")
	_press(_guest, "MP_CONNECT")
	await _reach(_host, MultiplayerScreen.Page.LOBBY)
	await _reach(_guest, MultiplayerScreen.Page.LOBBY)
	_press(_host, "MP_READY")
	_press(_guest, "MP_READY")
	await _reach(_host, MultiplayerScreen.Page.PLAYING)
	await _reach(_guest, MultiplayerScreen.Page.PLAYING)
	_guest.show_home()
	await _reach(_host, MultiplayerScreen.Page.ERROR)
	assert_str(_host.error_reason).is_equal(NetSession.REASON_QUIT)


func test_a_refused_room_code_leads_back_to_the_code() -> void:
	_go_online()
	_service.refuse_with = SignalClient.CLOSE_NO_ROOM
	_guest.enter_room("000000")
	await _reach(_guest, MultiplayerScreen.Page.ERROR)
	assert_str(_guest.error_reason).is_equal(WebRtcTransport.REASON_NO_ROOM)
	_press(_guest, "MP_ENTER_CODE")
	assert_int(_guest.page).is_equal(MultiplayerScreen.Page.CODE)
	_guest.go_back()
	assert_int(_guest.page).is_equal(MultiplayerScreen.Page.HOME)


func test_code_entry_by_grid_and_keyboard() -> void:
	_guest.show_code()
	var entry: CodeEntry = _guest._code_entry
	assert_bool(_button(_guest, "MP_CONNECT").disabled).is_true()
	var code: String = LanAddress.encode("192.168.1.20", EnetTransport.GAME_PORT)
	for character: String in code.replace("-", ""):
		entry.append_character(character.to_lower())
	assert_str(entry.code()).is_not_empty()
	assert_bool(_button(_guest, "MP_CONNECT").disabled).is_false()
	entry.erase_last()
	entry.append_character("0" if not code.ends_with("0") else "1")
	assert_str(entry.code()).is_empty()
	assert_bool(_button(_guest, "MP_CONNECT").disabled).is_true()
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_BACKSPACE
	key.pressed = true
	entry._unhandled_key_input(key)
	assert_int(entry.text.length()).is_equal(LanAddress.CODE_LENGTH - 1)


func test_every_page_gives_focus_to_a_button() -> void:
	_guest.show_home()
	assert_bool(_button(_guest, "MP_HOST").has_focus()).is_true()
	_guest.show_code()
	assert_object(_guest.get_viewport().gui_get_focus_owner()).is_not_null()
	_guest.show_error(NetSession.REASON_LOST)
	assert_bool(_button(_guest, "MP_JOIN_AGAIN").has_focus()).is_true()


func test_connection_choices_fit_a_small_phone_with_large_text() -> void:
	Accessibility.set_text_scale(1.5)
	_host.show_home()
	await get_tree().process_frame
	var choice: Control = _host.find_child("MP_LINK_WIFI", true, false)
	assert_object(choice).is_not_null()
	if choice != null:
		var flow: Control = choice.get_parent().get_parent()
		# 1170 units is the width of a phone 320 dp high; the frame of the window takes about 110 of them.
		assert_float(flow.get_combined_minimum_size().x).is_less(1060.0)
	Accessibility.set_text_scale(1.0)
