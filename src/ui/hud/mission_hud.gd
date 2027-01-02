# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Mission HUD (M3-06, docs/06-controls-ux.md §2): objective tracker, timer, stars preview, HP,
## band, ammo/missiles, radar, off-screen indicators, lock warning, radio box with subtitles and
## the end banner, warnings. Built from the reusable HUD component scenes of M3-12
## (`src/ui/hud/components/`, docs/assets/14-ui.md §4) and styled only by the project theme.
##
## Update model:
## - Signal-driven: objectives (state/progress), radio messages, mission end, HP (damaged/revived),
##   band (band_changed), threats (threat_changed), spawned units (Spawner signals).
## - Polled at STATUS_HZ (10 Hz): timer and ammo counters; the radar redraws at its own 10 Hz.
## - Per frame (presentation): off-screen indicator placement (camera projection), lock pulse and
##   the radio countdown.
## Two layouts: around the flight controls (view from above, M8-19) and, on a computer with the camera behind the
## aircraft, the instruments and glass panels of `PilotHud` (M8-21).
## Layout respects the display safe area (`safe_margins`). The HUD measures its own CPU time
## (`cost_ms_mean()`) for the budget probe (≤ 1 ms/frame on the Android reference device).
class_name MissionHud
extends CanvasLayer

## Radio acknowledgements per AiInputSource.Command.
const WING_ACK_KEYS: Array[StringName] = [&"HUD_WING_ACK_COVER", &"HUD_WING_ACK_ATTACK", &"HUD_WING_ACK_GROUND"]
const STATUS_HZ: float = 10.0
const EDGE_PAD: float = 16.0
## Group of the live HUD (the debug overlay reads its self-measured cost).
const GROUP: StringName = &"mission_hud"
## Radio box size and, on touch screens, its smallest width and its place under the mission prompt.
const RADIO_SIZE: Vector2 = Vector2(840, 80)
## Widest radio box on touch screens: a long line needs fewer rows above the aircraft.
const RADIO_TOUCH_WIDTH: float = 960.0
const RADIO_MIN_WIDTH: float = 280.0
const RADIO_TOUCH_TOP: float = 190.0
## Share of the screen height above the player's aircraft (its nose is at about 0.52): on small
## phones a long radio line starts higher instead of reaching it.
const RADIO_TOUCH_LIMIT: float = 0.5
const OBJECTIVES_LEFT: float = 110.0
## The clock's strip stands closer to the top edge than the other texts, clear of the throttle lever.
const TIMER_TOP: float = -7.0
## Top edge of the tutorial prompt as a share of the screen height.
const PROMPT_TOP: float = 0.225
const PROMPT_WIDTH: float = 1100.0
const PROMPT_SLIDE_S: float = 0.3
## Glass layout of the view behind the aircraft: left end and top of the objectives, top of the clock, prompt and
## warning, radio box (width, bottom edge from the lower edge of the screen).
const PILOT_LEFT: float = 133.0
const PILOT_LINES_TOP: float = 12.0
const PILOT_CLOCK_TOP: float = 8.0
const PILOT_CLOCK_HEIGHT: float = 34.0
const PILOT_WARNING_TOP: float = 116.0
const PILOT_PROMPT_TOP: float = 0.15
const PILOT_RADIO: Vector2 = Vector2(850.0, 212.0)
const PILOT_WING_TOP: float = 118.0
const PROMPTS: Array[StringName] = [UiFlightTheme.PROMPT, UiFlightTheme.PROMPT_SMALL, UiFlightTheme.PROMPT_TINY]
const PHONE_PROMPTS: Array[StringName] = [UiFlightTheme.PHONE_PROMPT, UiFlightTheme.PHONE_PROMPT_SMALL]
const STATE_ICONS: PackedStringArray = ["·", "▸", "✓", "✗"]
## Indexed by ObjectiveDef.Role: primary, secondary, bonus, stage.
const ROLE_PREFIX: PackedStringArray = ["", "(2) ", "★ ", "» "]
const SPEAKER_KEYS: PackedStringArray = HudRadioBox.SPEAKER_KEYS
const GOLD_TEXT: String = "res://src/ui/hud/gold_text.gdshader"
const COMPONENTS: String = "res://src/ui/hud/components/"

var controller: MissionController
var director: MissionDirector
var player: Aircraft
var contacts: HudContacts = HudContacts.new()
## Lines currently shown, objective id -> text (tests and probes read it).
var objective_lines: Dictionary[StringName, String] = {}
## Tutorial prompt shown now ("" when none); follows the active input device.
var prompt_text: String = ""
var frames_measured: int = 0
var cost_usec_total: int = 0
var cost_usec_max: int = 0
## Breakdown of `cost_usec_total`: HUD `_process`, radar `_draw`, indicator and gunsight.
var process_usec_total: int = 0
var radar_usec_total: int = 0
var indicators_usec_total: int = 0
## Recon camera viewfinder and progress ring (M4-01).
var camera_ring: HudCameraRing
## Bomb impact preview (M4-02).
var bomb_sight: HudBombSight
## Reticle and lead pipper of the fixed gun (M8-10).
var gunsight: HudGunsight
## Wingman command radial (M4-06); hidden without wingmen.
var wingman_radial: HudWingmanRadial

## Instruments of the view behind the aircraft.
var pilot_hud: PilotHud

## The glass layout is shown.
var _pilot: bool = false
## The screen is a phone's: smaller texts (M8-26).
var _small: bool = false
var _status_since: float = 0.0
var _out_of_bounds: bool = false
var _safe: MarginContainer
## Flight controls on the canvas, which the edge arrows keep clear of.
var _control_rects: Array[Rect2] = []
var _frame: Control
var _objectives: HudObjectiveTracker
var _timer: HudTimer
var _hp: HudHealthBar
var _band: HudBandGauge
var _ammo: HudAmmoPanel
var _ammo_text: String = ""
var _status: HudStatusPanel
var _status_row: HudStatusRow
var _radio: HudRadioBox
## Touch layout only (0 = desktop): normal and highest allowed top edge of the radio box.
var _radio_top: float = 0.0
var _radio_min_top: float = 0.0
var _warning: HudWarningBanner
var _banner: Label
var _prompt: Label
var _prompt_room: float = PROMPT_WIDTH
var _radar: RadarView
var _indicators: OffscreenIndicators
var _lock: LockWarning


func _ready() -> void:
	add_to_group(GROUP)
	_build()
	get_viewport().size_changed.connect(apply_safe_area)
	SafeArea.notifier().insets_changed.connect(apply_safe_area)
	apply_safe_area()
	var sandbox: Node = get_parent()
	# The free-flight key hint of the sandbox would overlap the objective tracker.
	var hint: CanvasItem = sandbox.get_node_or_null(^"SandboxMenu/Hint") as CanvasItem
	if hint != null:
		hint.visible = false
	controller = sandbox.get_node_or_null(^"MissionController") as MissionController
	if controller == null:
		return
	if controller.director != null:
		bind(controller)
	else:
		controller.mission_ready.connect(bind.bind(controller), CONNECT_ONE_SHOT)


## Connects to a running mission (called once its director has started).
func bind(p_controller: MissionController) -> void:
	controller = p_controller
	director = controller.director
	player = controller.sandbox.aircraft
	var menu: SandboxMenu = _sandbox_menu()
	if menu != null:
		menu.controls_changed.connect(_apply_view)
		menu.view_changed.connect(_apply_view)
	contacts.player = player
	contacts.player_team = player.definition.team
	contacts.bind_spawner(controller.spawner)
	_radar.contacts = contacts
	_bind_aircraft_type()
	player.definition_changed.connect(func(_def: AircraftDef) -> void: _bind_aircraft_type())
	_indicators.contacts = contacts
	_indicators.camera = controller.sandbox.camera_rig.camera
	bomb_sight.bind(player, controller.sandbox.camera_rig.camera, controller.sandbox.bomb_pool)
	bomb_sight.armed = pilot_hud.switches.armed_or_none
	gunsight.bind(player, controller.sandbox.camera_rig.camera)
	pilot_hud.bind(player, contacts, controller.sandbox.camera_rig.camera, gunsight)
	pilot_hud.sight_label.marks = _indicators.target_marks()
	_apply_view()
	_band.aircraft = player
	_lock.bind(player.combat_target)
	director.objective_state_changed.connect(_on_objective_state_changed)
	director.objective_progress_changed.connect(_on_objective_progress)
	director.message_requested.connect(show_message)
	director.mission_finished.connect(_on_mission_finished)
	player.health.damaged.connect(func(_applied: float, _info: DamageInfo) -> void: _refresh_hp())
	player.health.revived.connect(_refresh_hp)
	player.health.died.connect(func(_killer: Node) -> void: _refresh_hp())
	player.band_changed.connect(func(_old: AltitudeBand.Band, _new: AltitudeBand.Band) -> void: _refresh_band())
	player.out_of_bounds_warning.connect(func(active: bool) -> void: _out_of_bounds = active)
	camera_ring.photo_taken.connect(func() -> void: UiSounds.play(UiSounds.CONFIRM))
	camera_ring.interrupted.connect(func() -> void: UiSounds.play(UiSounds.ERROR))
	if controller.radio != null:
		controller.radio.line_requested.connect(show_message)
	if controller.wingmen != null:
		wingman_radial.bind(controller.wingmen)
		wingman_radial.command_selected.connect(_on_wingman_command)
	_rebuild_objectives()
	_refresh_hp()
	_band.set_band(player.flight.effective_band(), false)
	_refresh_status()


## Parts that depend on the aircraft type; again after an in-flight swap (M7-05).
func _bind_aircraft_type() -> void:
	if player.definition.radar_range > 0.0:
		_radar.range_m = player.definition.radar_range
		pilot_hud.map.range_m = _radar.range_m
	# No sound for a rejected Mark: the same press also starts the recon camera.
	if player.mark_ability != null:
		player.mark_ability.marked.connect(func(_target: CombatTarget) -> void: UiSounds.play(UiSounds.CONFIRM))
	_refresh_hp()
	_band.set_band(player.flight.effective_band(), false)


func _process(delta: float) -> void:
	var t0: int = Time.get_ticks_usec()
	if director != null:
		var runtimes: Array[ObjectiveRuntime] = director.objectives()
		camera_ring.set_state(
			HudCameraRing.progress_of(runtimes), player.camera_active(), HudCameraRing.photos_of(runtimes)
		)
		pilot_hud.sight_label.photo_progress = camera_ring.progress
		camera_ring.centre = gunsight.reticle_point if gunsight.has_label and gunsight.is_active else Vector2.INF
	_status_since += delta
	if _status_since >= 1.0 / STATUS_HZ:
		_status_since = 0.0
		_refresh_status()
	var own: int = Time.get_ticks_usec() - t0
	var radar_cost: int = _radar.take_draw_usec() + pilot_hud.take_draw_usec()
	var indicator_cost: int = _indicators.take_draw_usec() + gunsight.take_draw_usec()
	var cost: int = own + radar_cost + indicator_cost
	process_usec_total += own
	radar_usec_total += radar_cost
	indicators_usec_total += indicator_cost
	frames_measured += 1
	cost_usec_total += cost
	cost_usec_max = maxi(cost_usec_max, cost)


func cost_ms_mean() -> float:
	return cost_usec_total / 1000.0 / maxf(frames_measured, 1.0)


# --- Pure helpers (tested) ---


## "mm:ss"; INF or negative -> "--:--".
static func format_time(seconds: float) -> String:
	if is_inf(seconds) or seconds < 0.0:
		return "--:--"
	var whole: int = floori(seconds)
	return "%02d:%02d" % [whole / 60, whole % 60]


static func stars_text(stars: int) -> String:
	return "★".repeat(stars) + "☆".repeat(3 - stars)


## Stars the player would get if the mission ended successfully now (0 once the primary failed).
static func preview_stars(runtimes: Array[ObjectiveRuntime]) -> int:
	var secondaries: int = 0
	var secondaries_done: int = 0
	var bonus_done: bool = false
	for runtime: ObjectiveRuntime in runtimes:
		match runtime.def.role:
			ObjectiveDef.Role.PRIMARY, ObjectiveDef.Role.STAGE:
				if runtime.state == ObjectiveDef.State.FAILED:
					return 0
			ObjectiveDef.Role.SECONDARY:
				secondaries += 1
				if runtime.state == ObjectiveDef.State.COMPLETED:
					secondaries_done += 1
			ObjectiveDef.Role.BONUS:
				bonus_done = runtime.state == ObjectiveDef.State.COMPLETED
	return MissionResult.compute_stars(true, secondaries, secondaries_done, bonus_done)


## Tracker line: state icon, role prefix, title and "n/goal" when the goal counts several things.
static func objective_line(runtime: ObjectiveRuntime, title: String) -> String:
	var text: String = "%s %s%s" % [STATE_ICONS[runtime.state], ROLE_PREFIX[runtime.def.role], title]
	if runtime.state != ObjectiveDef.State.ACTIVE:
		return text
	if runtime.def is SurviveForDef:
		# Progress counts seconds: show the time still to hold.
		text += "  %s" % format_time(maxf(runtime.goal - runtime.progress, 0.0))
	elif runtime.goal > 1:
		text += "  %d/%d" % [runtime.progress, runtime.goal]
	var destroy: DestroyTargetsDef = runtime.def as DestroyTargetsDef
	if destroy != null and destroy.fail_count > 0 and destroy.fail_area_marker != &"":
		text += "  ⚠ " + TranslationServer.translate(&"HUD_BREACHED") % [runtime.breached, destroy.fail_count]
	return text


## Shown when active or finished; hidden-until-active objectives stay hidden while INACTIVE.
static func objective_visible(runtime: ObjectiveRuntime) -> bool:
	return runtime.state != ObjectiveDef.State.INACTIVE or not runtime.def.hidden_until_active


## Margins (left, top, right, bottom) in viewport units that keep the HUD inside `safe` (screen
## pixels) when a window of `window_size` pixels shows a viewport of `viewport_size` units.
static func safe_margins(window_size: Vector2i, safe: Rect2i, viewport_size: Vector2) -> Vector4:
	if window_size.x <= 0 or window_size.y <= 0 or safe.size.x <= 0 or safe.size.y <= 0:
		return Vector4.ZERO
	var insets: Vector4 = SafeArea.insets_of(Rect2i(Vector2i.ZERO, window_size), safe)
	return SafeArea.to_viewport(insets, Vector2(window_size), viewport_size)


## Accessibility / test text of the ammo panel: "Ammo n   Msl n   Flr n".
static func ammo_text(aircraft: Aircraft) -> String:
	var counts: PackedStringArray = HudAmmoPanel.counts_of(aircraft)
	var text: String = "Ammo %s" % counts[0]
	if counts[1] != "":
		text += "   Msl %s" % counts[1]
	if counts[2] != "":
		text += "   Flr %s" % counts[2]
	if counts[3] != "":
		text += "   Bmb %s" % counts[3]
	return text


# --- View state (tests) ---


func clock_text() -> String:
	return _timer.display_text()


func hp_text() -> String:
	return _hp.caption()


func band_text() -> String:
	return _band.caption()


func status_ammo_text() -> String:
	return _ammo_text


func radio_text() -> String:
	return _radio.current_text()


func warning_text() -> String:
	return _warning.current_text()


func health_bar() -> HudHealthBar:
	return _hp


func band_gauge() -> HudBandGauge:
	return _band


func radio_box() -> HudRadioBox:
	return _radio


func warning_banner() -> HudWarningBanner:
	return _warning


func objective_tracker() -> HudObjectiveTracker:
	return _objectives


func banner_text() -> String:
	return _banner.text if _banner.visible else ""


func safe_area_margins() -> Vector4:
	return Vector4(
		_safe.get_theme_constant(&"margin_left"),
		_safe.get_theme_constant(&"margin_top"),
		_safe.get_theme_constant(&"margin_right"),
		_safe.get_theme_constant(&"margin_bottom")
	)


func radar() -> RadarView:
	return _radar


func lock_warning() -> LockWarning:
	return _lock


func indicators() -> OffscreenIndicators:
	return _indicators


# --- Updates ---


func apply_safe_area() -> void:
	# SafeArea ignores the display value in a desktop window (it is reported for the whole screen).
	set_safe_margins(SafeArea.insets(_safe.get_viewport()))
	_place_around_controls()


## Takes over the camera's view. A computer has the glass instruments in every view (M8-40); with touch controls only
## the compass and the ladder join them, while the camera is behind the aircraft.
func _apply_view() -> void:
	var menu: SandboxMenu = _sandbox_menu()
	var behind: bool = menu != null and menu.looks_ahead()
	_pilot = menu != null and menu.touch_controls == null
	pilot_hud.compact = not _pilot
	pilot_hud.visible = _pilot or behind
	gunsight.at_target = behind
	gunsight.has_label = pilot_hud.visible
	_objectives.glass = _pilot
	_timer.glass = _pilot
	_radio.glass = _pilot
	_status.visible = not _pilot
	_radar.visible = not _pilot
	if player != null and director != null:
		_rebuild_objectives()
	if _pilot:
		_control_rects.clear()
		_apply_text_size()
		_place_pilot()
	else:
		_place_around_controls()


## Glass layout: panels on the edges of the screen, the radio under the aircraft.
func _place_pilot() -> void:
	var view: Vector2 = _safe.get_viewport_rect().size
	var margins: Vector4 = safe_area_margins()
	var insets: Vector4 = margins - Vector4.ONE * EDGE_PAD
	var origin: Vector2 = Vector2(margins.x, margins.y)
	var clock_top: float = insets.y + PILOT_CLOCK_TOP - origin.y
	_anchor(
		_timer,
		Control.PRESET_TOP_RIGHT,
		Vector2(-_timer.get_combined_minimum_size().x, clock_top),
		Vector2(0.0, clock_top + PILOT_CLOCK_HEIGHT)
	)
	_timer.bleed = margins.z
	_timer.bleed_top = PILOT_CLOCK_TOP + insets.y
	var left: float = insets.x + PILOT_LEFT - origin.x
	_objectives.max_width = (
		view.x * 0.5 - insets.x - PILOT_LEFT - CompassBand.NARROWEST * 0.5 - HudObjectiveTracker.GLASS_PAD.x * 2.0
	)
	var lines_top: float = insets.y + PILOT_LINES_TOP - origin.y
	_anchor(_objectives, Control.PRESET_TOP_LEFT, Vector2(left, lines_top), Vector2(left + 100.0, lines_top + 60.0))
	_objectives.bleed = PILOT_LINES_TOP + insets.y
	_radio_top = 0.0
	_radio.max_height = 0.0
	_place_instruments()
	var radio_width: float = pilot_hud.middle_width(PILOT_RADIO.x)
	# Above the status panel when enlarged text makes it higher.
	var status_height: float = pilot_hud.status.get_combined_minimum_size().y + EDGE_PAD
	var radio_foot: float = margins.w - insets.w - maxf(PILOT_RADIO.y, status_height)
	_anchor(
		_radio,
		Control.PRESET_CENTER_BOTTOM,
		Vector2(-radio_width * 0.5, radio_foot - 10.0),
		Vector2(radio_width * 0.5, radio_foot)
	)
	_radio.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_warning.offset_top = insets.y + PILOT_WARNING_TOP - origin.y
	_warning.offset_bottom = _warning.offset_top + 44.0
	_prompt_room = PROMPT_WIDTH
	_fit_prompt()
	_prompt.offset_top = view.y * PILOT_PROMPT_TOP - origin.y
	_prompt.offset_bottom = _prompt.offset_top + 60.0
	_lift_radio()
	var wing: Vector2 = Vector2(_frame.size.x - HudWingmanRadial.BUTTON_SIZE.x * 0.5, PILOT_WING_TOP - origin.y)
	wingman_radial.place_beside(wing, wing - Vector2(HudWingmanRadial.OPTION_OFFSETS[2].x, 0.0))
	_place_instruments()


## Compass between the panels at the top edge; without room for it the edge arrows show the directions.
func _place_instruments() -> void:
	var margins: Vector4 = safe_area_margins()
	var insets: Vector4 = margins - Vector4.ONE * EDGE_PAD
	var lines: Rect2 = _objectives.text_rect()
	var clock: Rect2 = _timer.text_rect()
	pilot_hud.place(insets, lines.end.x, clock.position.x)
	_indicators.edge_arrows = not (pilot_hud.has_compass() and _sandbox_menu().looks_ahead())


func _sandbox_menu() -> SandboxMenu:
	return get_parent().get_node_or_null(^"SandboxMenu") as SandboxMenu


## Lays the HUD around the flight controls: radar inside the stick, status panel between stick and buttons.
func _place_around_controls() -> void:
	if _radar == null:
		return
	_apply_text_size()
	if _pilot:
		_place_pilot()
		return
	var sandbox_menu: SandboxMenu = _sandbox_menu()
	if sandbox_menu == null or sandbox_menu.touch_controls == null:
		return
	var touch_controls: TouchControls = sandbox_menu.touch_controls
	if not touch_controls.layout_changed.is_connected(_place_around_controls):
		touch_controls.layout_changed.connect(_place_around_controls)
		touch_controls.visibility_changed.connect(_place_around_controls)
	var layout: TouchLayout = touch_controls.layout
	var touch_to_frame: Transform2D = (
		_frame.get_global_transform_with_canvas().affine_inverse() * touch_controls.get_global_transform_with_canvas()
	)
	var radar_top_left: Vector2 = touch_to_frame * (layout.radar_center - Vector2.ONE * layout.radar_radius)
	var radar_bottom_right: Vector2 = touch_to_frame * (layout.radar_center + Vector2.ONE * layout.radar_radius)
	# A gamepad hides the touch controls: then the radar brings its own glass.
	_radar.compact_mode = touch_controls.visible
	_radar.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_radar.position = radar_top_left
	_radar.size = radar_bottom_right - radar_top_left
	_radar.queue_redraw()
	# Keep the status panel and the objective tracker clear of the touch buttons (found on a
	# 20:9 emulator AVD: the panel covered 2ND, the tracker covered pause).
	var cluster: Rect2 = touch_to_frame * HudTouchGeometry.action_cluster_rect(layout)
	var pause_rect: Rect2 = touch_to_frame * HudTouchGeometry.button_rect(layout, TouchLayout.TouchButton.PAUSE)
	_control_rects = HudTouchGeometry.control_rects(layout, touch_controls.get_global_transform_with_canvas())
	var frame_size: Vector2 = _frame.size
	if wingman_radial != null:
		var special: Rect2 = touch_to_frame * HudTouchGeometry.button_rect(layout, TouchLayout.TouchButton.SPECIAL)
		var toggle: Vector2 = HudTouchGeometry.wingman_toggle(
			special, touch_to_frame * layout.lever_rect, HudWingmanRadial.BUTTON_SIZE, EDGE_PAD * 0.5
		)
		var step: float = HudWingmanRadial.OPTION_OFFSETS[2].x
		wingman_radial.place_beside(
			toggle, HudTouchGeometry.wingman_options(cluster, frame_size.x, toggle.y, step, step)
		)
	if _status != null:
		_status.place_between(Rect2(radar_top_left, radar_bottom_right - radar_top_left), cluster)
		if _radio != null:
			var obstacles: Array[Rect2] = [Rect2(radar_top_left, radar_bottom_right - radar_top_left)]
			for control: Rect2 in HudTouchGeometry.action_rects(layout):
				obstacles.append(touch_to_frame * control)
			obstacles.append(wingman_radial.get_rect())
			var radio_top: float = maxf(RADIO_TOUCH_TOP, pause_rect.end.y + EDGE_PAD)
			var span: Vector2 = HudTouchGeometry.free_span(
				obstacles, frame_size.x, pause_rect.end.y + EDGE_PAD, _radio_limit(), EDGE_PAD
			)
			var radio_rect: Rect2 = HudTouchGeometry.radio_rect_in(
				span, frame_size.x, radio_top, Vector2(RADIO_TOUCH_WIDTH, RADIO_SIZE.y), RADIO_MIN_WIDTH
			)
			_anchor(_radio, Control.PRESET_TOP_LEFT, radio_rect.position, radio_rect.end)
			_radio.grow_vertical = Control.GROW_DIRECTION_END
			_radio_top = radio_top
			_radio_min_top = pause_rect.end.y + EDGE_PAD
			_lift_radio()
	_place_top_row(pause_rect, touch_to_frame * layout.lever_rect)
	_place_instruments()


## Small texts on a phone with touch controls; a tablet and a computer keep the larger ones.
func _apply_text_size() -> void:
	var small: bool = not _pilot and UiScreenTheme.is_compact(_safe.get_viewport_rect().size)
	if small == _small:
		return
	_small = small
	_objectives.small = small
	_radio.small = small
	_warning.small = small
	_banner.theme_type_variation = UiFlightTheme.PHONE_BANNER if small else UiTheme.HUD_BANNER


## Objectives beside the pause button, the clock on a strip that ends at the edge of the screen. The left-handed
## layout has pause on the right and the lever on the left.
func _place_top_row(pause_rect: Rect2, lever_rect: Rect2) -> void:
	if _objectives == null or _timer == null:
		return
	var middle: float = _frame.size.x * 0.5
	var pause_left: bool = pause_rect.get_center().x < middle
	var left: float = maxf(OBJECTIVES_LEFT, (pause_rect if pause_left else lever_rect).end.x + EDGE_PAD)
	var right: float = 0.0 if pause_left else pause_rect.position.x - EDGE_PAD - _frame.size.x
	_timer.offset_top = TIMER_TOP
	_timer.offset_bottom = TIMER_TOP + 44.0
	_objectives.offset_top = 0.0
	_objectives.offset_bottom = 120.0
	_warning.offset_top = 60.0
	_warning.offset_bottom = 104.0
	_timer.offset_right = right
	_timer.offset_left = right - _timer.get_combined_minimum_size().x - HudTimer.FADE
	_timer.bleed = _safe.get_theme_constant(&"margin_right") if pause_left else 0
	_objectives.max_width = maxf(_frame.size.x + _timer.offset_left - left, 200.0)
	_objectives.offset_left = left
	_objectives.offset_right = left + _objectives.max_width
	# The prompt keeps clear of the lever, which reaches this high on phones.
	_prompt_room = PROMPT_WIDTH
	var lever_side: float = minf(absf(lever_rect.position.x - middle), absf(lever_rect.end.x - middle)) - EDGE_PAD * 1.5
	if lever_rect.position.y < _frame.size.y * PROMPT_TOP + 60.0:
		_prompt_room = minf(PROMPT_WIDTH, lever_side * 2.0)
	_fit_prompt()
	_prompt.offset_top = _safe.get_viewport_rect().size.y * PROMPT_TOP - _frame.global_position.y
	_prompt.offset_bottom = _prompt.offset_top + 60.0


## The largest size that keeps the prompt on one line; the smallest one may wrap.
func _fit_prompt() -> void:
	_prompt.offset_left = -_prompt_room * 0.5
	_prompt.offset_right = _prompt_room * 0.5
	for variation: StringName in PHONE_PROMPTS if _small else PROMPTS:
		_prompt.theme_type_variation = variation
		var font: Font = _prompt.get_theme_font(&"font")
		var font_size: int = _prompt.get_theme_font_size(&"font_size")
		if font.get_string_size(_prompt.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x <= _prompt_room:
			break
	(_prompt.material as ShaderMaterial).set_shader_parameter(&"line_height", float(_prompt.get_line_height()))


## Slim version on computers (M8-91): the aircraft stands where the radio was, so the box goes to the top, below the
## warnings and what is written there.
func _raise_radio() -> void:
	var top: float = _warning.offset_bottom + EDGE_PAD
	if _prompt.visible:
		top = maxf(top, _prompt.position.y + _prompt.get_minimum_size().y + EDGE_PAD)
	top = maxf(top, _objectives.text_rect().end.y - _frame.global_position.y + EDGE_PAD)
	if _radio.anchor_top == 0.0 and is_equal_approx(top, _radio.offset_top):
		return
	var half: float = pilot_hud.middle_width(PILOT_RADIO.x) * 0.5
	_anchor(_radio, Control.PRESET_CENTER_TOP, Vector2(-half, top), Vector2(half, top + 10.0))
	_radio.grow_vertical = Control.GROW_DIRECTION_END


## Lowest bottom edge of the radio box on touch screens (frame units): above the player's aircraft.
func _radio_limit() -> float:
	return _safe.get_viewport_rect().size.y * RADIO_TOUCH_LIMIT - _frame.global_position.y


## Touch layout: moves a tall radio box up so that it ends above the aircraft, but not into the
## objectives or the tutorial prompt; enlarged text shrinks when that is not enough.
func _lift_radio() -> void:
	if _pilot and SlimBuild.has_new_flight():
		_raise_radio()
		return
	if _radio_top <= 0.0:
		return
	var limit: float = _radio_limit()
	var highest: float = maxf(_radio_min_top, _objectives.get_rect().end.y)
	if _prompt.visible:
		highest = maxf(highest, _prompt.position.y + _prompt.get_minimum_size().y + EDGE_PAD)
	# From behind the aircraft the player looks at what lies ahead: the box stays at the top there.
	var normal: float = highest if pilot_hud.visible else _radio_top
	_radio.max_height = maxf(limit - minf(highest, normal), RADIO_SIZE.y)
	# The height the box needs, not its size: moving one edge changes the size and calls this again, and
	# with the size each nested call found another place until the stack overflowed.
	var height: float = maxf(_radio.get_combined_minimum_size().y, RADIO_SIZE.y)
	var top: float = HudTouchGeometry.radio_top_above(normal, highest, limit, height)
	if is_equal_approx(top, _radio.offset_top):
		return
	_radio.offset_top = top
	_radio.offset_bottom = top + RADIO_SIZE.y


func set_safe_margins(m: Vector4) -> void:
	_safe.add_theme_constant_override(&"margin_left", roundi(m.x + EDGE_PAD))
	_safe.add_theme_constant_override(&"margin_top", roundi(m.y + EDGE_PAD))
	_safe.add_theme_constant_override(&"margin_right", roundi(m.z + EDGE_PAD))
	_safe.add_theme_constant_override(&"margin_bottom", roundi(m.w + EDGE_PAD))


func show_message(message: ShowMessageActionDef) -> void:
	_radio.enqueue(message)


## Radio acknowledgement of a wingman command (the issued one: no target → "covering you").
func _on_wingman_command(_requested: AiInputSource.Command, issued: AiInputSource.Command) -> void:
	var ack: ShowMessageActionDef = ShowMessageActionDef.new()
	ack.speaker = ShowMessageActionDef.Speaker.WINGMAN
	ack.text_key = WING_ACK_KEYS[issued]
	ack.duration_s = 2.5
	show_message(ack)


func _refresh_status() -> void:
	if director == null:
		return
	var limit: float = director.time_left()
	var clock: String = format_time(limit if not is_inf(limit) else director.time_s)
	_timer.set_state(clock, preview_stars(director.objectives()))
	var counts: PackedStringArray = HudAmmoPanel.counts_of(player)
	_ammo.set_counts(counts[0], counts[1], counts[2], counts[3])
	var mark: MarkAbility = player.mark_ability
	_ammo.set_mark(mark != null and not player.is_destroyed(), mark.cooldown_ratio() if mark != null else 1.0)
	_ammo_text = ammo_text(player)
	var missile: bool = player.combat_target.incoming_missiles > 0
	var pull_up: bool = player.must_pull_up()
	_warning.set_warning(
		HudWarningBanner.most_urgent(pull_up, missile, _hp.is_low(), _out_of_bounds, player.is_stalled())
	)
	contacts.refresh_objective_units(director.objectives())
	_refresh_prompt()
	pilot_hud.sight_label.muted = not _pilot and _radio.visible
	_indicators.avoid = _text_rects()
	if _warning.visible:
		_indicators.avoid.append(_warning.get_global_rect())
	_lock.keep_below(_indicators.avoid)
	_indicators.avoid.append(_lock.label_rect())
	_indicators.avoid.append(gunsight.area())
	_indicators.avoid.append(pilot_hud.sight_label.area())
	_indicators.avoid.append_array(_control_rects)
	if _pilot:
		_indicators.avoid.append_array(pilot_hud.panel_rects())
		if SlimBuild.has_new_flight():
			gunsight.top_edge = _sight_top()
	else:
		_indicators.avoid.append(_status.get_global_rect())
	if wingman_radial != null and wingman_radial.visible:
		_indicators.avoid.append(wingman_radial.get_global_rect())


## Row above which the gunsight would stand behind the compass or, with the picture tilted for the bombs, the radio.
func _sight_top() -> float:
	var edge: float = pilot_hud.compass_rect().end.y
	if _radio.visible and controller.sandbox.camera_rig.bomb_point.is_finite():
		edge = maxf(edge, _radio.get_global_rect().end.y)
	return edge + HudGunsight.LOCK_RADIUS


## Canvas rectangles of the text at the top of the screen, which the edge arrows keep clear of.
func _text_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = [_objectives.text_rect(), _timer.text_rect()]
	if pilot_hud.has_compass():
		rects.append(pilot_hud.compass_rect())
	if _radio.visible:
		rects.append(_radio.get_global_rect())
	if _prompt.visible:
		var font: Font = _prompt.get_theme_font(&"font")
		var font_size: int = _prompt.get_theme_font_size(&"font_size")
		var width: float = (
			font.get_multiline_string_size(_prompt.text, HORIZONTAL_ALIGNMENT_CENTER, _prompt.size.x, font_size).x
		)
		var box: Rect2 = _prompt.get_global_rect()
		rects.append(Rect2(box.get_center().x - width * 0.5, box.position.y, width, _prompt.get_minimum_size().y))
	return rects


func _input(event: InputEvent) -> void:
	# Device-specific prompts switch as soon as another device is used.
	if InputDevice.observe(event) and director != null:
		_refresh_prompt()


## Text of the current tutorial step for the active device; "" outside tutorials and between steps.
static func tutorial_prompt(runtimes: Array[ObjectiveRuntime]) -> String:
	for runtime: ObjectiveRuntime in runtimes:
		if not runtime.is_active():
			continue
		var step: TutorialStepDef = runtime.current_step()
		if step == null:
			continue
		var text: String = InputDevice.prompt(step.prompt_key)
		if runtime.step_wrong_band:
			text += "\n" + TranslationServer.translate(&"TUT_WRONG_BAND") % HudBandGauge.band_name(step.band)
		return text
	return ""


## True while a tutorial step asks for a ground target and the aircraft still carries bombs.
func _bombs_would_help() -> bool:
	if prompt_text == "" or player.bomb_bay == null or player.bomb_bay.ammo_left <= 0:
		return false
	var step: TutorialStepDef = ControlHint.step_of(director.objectives())
	if step == null or step.check != TutorialStepDef.Check.DESTROY_GROUP:
		return false
	return contacts.objective_units.any(func(unit: Node3D) -> bool: return unit is GroundSite)


## Recon camera progress of the photo closest to done ("" when no photo is being taken).
static func camera_status(runtimes: Array[ObjectiveRuntime]) -> String:
	var best: float = HudCameraRing.progress_of(runtimes)
	if best <= 0.0:
		return ""
	return TranslationServer.translate(&"HUD_CAMERA") % mini(floori(best * 100.0), 99)


func _refresh_prompt() -> void:
	prompt_text = tutorial_prompt(director.objectives())
	if _bombs_would_help():
		prompt_text += "\n" + InputDevice.prompt(&"TUT_BOMBS")
	if prompt_text == "":
		prompt_text = camera_status(director.objectives())
	var in_reach: bool = HudContacts.photo_in_reach(director.objectives(), director.world)
	pilot_hud.switches.photo_plate.is_lit = in_reach
	if prompt_text == "" and in_reach:
		var key: String = KeyNames.of(InputActions.PHOTO)
		prompt_text = tr("HUD_PHOTO_NOW") % (key if key != "" else tr("TOUCH_PHOTO"))
	_show_hint()
	if _prompt.text == prompt_text and _prompt.visible == (prompt_text != ""):
		return
	var is_new: bool = prompt_text != "" and not _prompt.visible
	_set_text(_prompt, prompt_text)
	_fit_prompt()
	_prompt.visible = prompt_text != ""
	if is_new and is_inside_tree():
		_prompt.pivot_offset = Vector2(_prompt.size.x * 0.5, 0.0)
		var tween: Tween = _prompt.create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		tween.tween_property(_prompt, ^"scale", Vector2.ONE, PROMPT_SLIDE_S).from(Vector2.ONE * 0.85)
		tween.parallel().tween_property(_prompt, ^"modulate:a", 1.0, PROMPT_SLIDE_S * 0.6).from(0.0)


## The flight controls point at what the tutorial asks for.
func _show_hint() -> void:
	var menu: SandboxMenu = _sandbox_menu()
	if menu != null and menu.touch_controls != null:
		menu.touch_controls.set_hint(ControlHint.step_of(director.objectives()), player.flight.effective_band())
		menu.touch_controls.bombs_wanted = bomb_sight.on_target


## Assigns only on change: a new text re-shapes the label.
static func _set_text(label: Label, text: String) -> void:
	if label.text != text:
		label.text = text


func _refresh_hp() -> void:
	_hp.set_ratio(player.health.ratio())


func _refresh_band() -> void:
	_band.set_band(player.flight.effective_band())


## Tracker lines (at most `HudObjectiveTracker.MAX_LINES`, most relevant first); `objective_lines`
## holds the lines shown. Active objectives' markers become radar objective points.
func _rebuild_objectives() -> void:
	objective_lines.clear()
	var shown: Array[ObjectiveRuntime] = []
	shown.assign(director.objectives().filter(objective_visible))
	contacts.refresh_points(shown, director.world)
	var entries: Array[HudObjectiveTracker.Entry] = []
	var texts: Dictionary[StringName, String] = {}
	for runtime: ObjectiveRuntime in shown:
		var line: String = objective_line(runtime, tr(runtime.def.title_key))
		texts[runtime.def.id] = line
		entries.append(HudObjectiveTracker.Entry.new(runtime.def, runtime.state, line))
	for id: StringName in _objectives.show_entries(entries):
		objective_lines[id] = texts[id]


func _on_objective_state_changed(_id: StringName, _old: ObjectiveDef.State, _new: ObjectiveDef.State) -> void:
	_rebuild_objectives()
	_refresh_status()


func _on_objective_progress(_id: StringName, _progress: int, _goal: int) -> void:
	_rebuild_objectives()


func _on_mission_finished(result: MissionResult) -> void:
	_refresh_status()
	var title: String = tr("RESULT_COMPLETE" if result.succeeded() else "RESULT_FAILED")
	var kills: String = tr("RESULT_KILLS") % result.kills
	_banner.text = "%s\n%s   %s   %s" % [title, stars_text(result.stars), kills, format_time(result.time_s)]
	_banner.visible = true


# --- Layout ---


func _build() -> void:
	_indicators = _component("hud_offscreen_indicators")
	add_child(_indicators)
	_lock = _component("hud_lock_warning")
	add_child(_lock)
	camera_ring = _component("hud_camera_ring")
	add_child(camera_ring)
	bomb_sight = _component("hud_bomb_sight")
	add_child(bomb_sight)
	gunsight = _component("hud_gunsight")
	add_child(gunsight)
	pilot_hud = PilotHud.new()
	pilot_hud.compact = true
	pilot_hud.visible = false
	add_child(pilot_hud)
	_safe = MarginContainer.new()
	_safe.name = "SafeArea"
	_safe.set_anchors_preset(Control.PRESET_FULL_RECT)
	_safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_safe)
	_frame = Control.new()
	_frame.name = "Frame"
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_safe.add_child(_frame)
	_frame.item_rect_changed.connect(_place_around_controls)
	_objectives = _component("hud_objective_tracker")
	_anchor(_objectives, Control.PRESET_TOP_LEFT, Vector2(OBJECTIVES_LEFT, 0), Vector2(OBJECTIVES_LEFT + 790.0, 120))
	_frame.add_child(_objectives)
	_timer = _component("hud_timer")
	_anchor(_timer, Control.PRESET_TOP_RIGHT, Vector2(-420, TIMER_TOP), Vector2(0, TIMER_TOP + 44.0))
	_frame.add_child(_timer)
	_radar = _component("hud_radar")
	# Without flight controls (sandboxes); a mission puts the radar inside the stick.
	_anchor(_radar, Control.PRESET_CENTER_RIGHT, Vector2(-180, -150), Vector2(0, 30))
	_frame.add_child(_radar)
	_status = HudStatusPanel.new()
	_status.place_in_corner()
	_frame.add_child(_status)
	_hp = _component("hud_health_bar")
	_band = _component("hud_band_gauge")
	_ammo = _component("hud_ammo_panel")
	_status_row = HudStatusRow.new(_band, _ammo)
	for node: Control in [_hp, _status_row]:
		_status.add_child(node)
	_radio = _component("hud_radio_box")
	# Above the status panel, which it would cover otherwise (QA F4); a long line grows it upwards.
	var radio_bottom: float = -HudStatusPanel.WIDEST.y - EDGE_PAD
	_anchor(
		_radio,
		Control.PRESET_CENTER_BOTTOM,
		Vector2(-RADIO_SIZE.x * 0.5, radio_bottom - RADIO_SIZE.y),
		Vector2(RADIO_SIZE.x * 0.5, radio_bottom)
	)
	_radio.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_frame.add_child(_radio)
	_warning = _component("hud_warning_banner")
	_anchor(_warning, Control.PRESET_CENTER_TOP, Vector2(-400, 60), Vector2(400, 104))
	_frame.add_child(_warning)
	_banner = _label("", UiTheme.HUD_BANNER)
	_banner.name = "Banner"
	_anchor(_banner, Control.PRESET_CENTER, Vector2(-520, -170), Vector2(520, -30))
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_banner.visible = false
	_frame.add_child(_banner)
	_prompt = _label("", UiFlightTheme.PROMPT)
	_prompt.name = "TutorialPrompt"
	_anchor(_prompt, Control.PRESET_CENTER_TOP, Vector2(-PROMPT_WIDTH * 0.5, 110), Vector2(PROMPT_WIDTH * 0.5, 170))
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_prompt.visible = false
	_frame.add_child(_prompt)
	var gold: ShaderMaterial = ShaderMaterial.new()
	gold.shader = load(GOLD_TEXT)
	_prompt.material = gold
	wingman_radial = _component("hud_wingman_radial")
	wingman_radial.name = "WingmanRadial"
	_anchor(wingman_radial, Control.PRESET_TOP_RIGHT, Vector2(-300, 70), Vector2(-40, 260))
	_frame.add_child(wingman_radial)
	for node: Control in [_radio, _objectives, _prompt]:
		node.resized.connect(_lift_radio)
	_objectives.sort_children.connect(_place_instruments)
	_prompt.visibility_changed.connect(_lift_radio)


## Instance of a HUD component scene (`src/ui/hud/components/<file>.tscn`).
static func _component(file: String) -> Node:
	var scene: PackedScene = load(COMPONENTS + file + ".tscn")
	return scene.instantiate()


static func _anchor(control: Control, preset: Control.LayoutPreset, top_left: Vector2, bottom_right: Vector2) -> void:
	control.set_anchors_preset(preset)
	control.offset_left = top_left.x
	control.offset_top = top_left.y
	control.offset_right = bottom_right.x
	control.offset_bottom = bottom_right.y
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE


static func _label(text: String, variation: StringName) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.theme_type_variation = variation
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
