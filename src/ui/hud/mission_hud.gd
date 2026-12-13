# SPDX-License-Identifier: GPL-2.0-only
## Mission HUD (M3-06, docs/06-controls-ux.md §2): objective tracker, timer, stars preview, HP,
## band, ammo/missiles, radar, off-screen indicators, lock warning, radio box with subtitles and
## the end banner. Final look (theme, components, icons) comes with M3-12.
##
## Update model:
## - Signal-driven: objectives (state/progress), radio messages, mission end, HP (damaged/revived),
##   band (band_changed), threats (threat_changed), spawned units (Spawner signals).
## - Polled at STATUS_HZ (10 Hz): timer and ammo counters; the radar redraws at its own 10 Hz.
## - Per frame (presentation): off-screen indicator placement (camera projection), lock pulse and
##   the radio countdown.
## Layout respects the display safe area (`safe_margins`). The HUD measures its own CPU time
## (`cost_ms_mean()`) for the budget probe (≤ 1 ms/frame on the Android reference device).
class_name MissionHud
extends CanvasLayer

const STATUS_HZ: float = 10.0
const EDGE_PAD: float = 16.0
const FONT_SIZE: int = 24
const OUTLINE: Color = Color(0.0549, 0.0902, 0.149, 1)
const STATE_ICONS: PackedStringArray = ["·", "▸", "✓", "✗"]
const ROLE_PREFIX: PackedStringArray = ["", "(2) ", "★ "]
const SPEAKER_KEYS: PackedStringArray = ["COMMAND", "WINGMAN", "GROUND", "RED"]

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
## Breakdown of `cost_usec_total`: HUD `_process`, radar `_draw`, indicator `_draw`.
var process_usec_total: int = 0
var radar_usec_total: int = 0
var indicators_usec_total: int = 0

var _status_since: float = 0.0
var _radio_queue: Array[ShowMessageActionDef] = []
var _radio_left: float = 0.0
var _safe: MarginContainer
var _objectives: VBoxContainer
var _clock: Label
var _hp: Label
var _hp_bar: ProgressBar
var _band: Label
var _ammo: Label
var _radio: PanelContainer
var _radio_label: Label
var _banner: Label
var _prompt: Label
var _radar: RadarView
var _indicators: OffscreenIndicators
var _lock: LockWarning


func _ready() -> void:
	_build()
	get_viewport().size_changed.connect(apply_safe_area)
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
	contacts.player = player
	contacts.player_team = player.definition.team
	contacts.bind_spawner(controller.spawner)
	_radar.contacts = contacts
	_indicators.contacts = contacts
	_indicators.camera = controller.sandbox.camera_rig.camera
	_lock.bind(player.combat_target)
	director.objective_state_changed.connect(_on_objective_state_changed)
	director.objective_progress_changed.connect(_on_objective_progress)
	director.message_requested.connect(show_message)
	director.mission_finished.connect(_on_mission_finished)
	player.health.damaged.connect(func(_applied: float, _info: DamageInfo) -> void: _refresh_hp())
	player.health.revived.connect(_refresh_hp)
	player.health.died.connect(func(_killer: Node) -> void: _refresh_hp())
	player.band_changed.connect(func(_old: AltitudeBand.Band, _new: AltitudeBand.Band) -> void: _refresh_band())
	_rebuild_objectives()
	_refresh_hp()
	_refresh_band()
	_refresh_status()


func _process(delta: float) -> void:
	var t0: int = Time.get_ticks_usec()
	_status_since += delta
	if _status_since >= 1.0 / STATUS_HZ:
		_status_since = 0.0
		_refresh_status()
	if _radio_left > 0.0:
		_radio_left -= delta
		if _radio_left <= 0.0:
			_next_message()
	var own: int = Time.get_ticks_usec() - t0
	var radar_cost: int = _radar.take_draw_usec()
	var indicator_cost: int = _indicators.take_draw_usec()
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
			ObjectiveDef.Role.PRIMARY:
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
	var scale: Vector2 = viewport_size / Vector2(window_size)
	var left: float = maxf(safe.position.x, 0) * scale.x
	var top: float = maxf(safe.position.y, 0) * scale.y
	var right: float = maxf(window_size.x - safe.end.x, 0) * scale.x
	var bottom: float = maxf(window_size.y - safe.end.y, 0) * scale.y
	return Vector4(left, top, right, bottom)


static func ammo_text(aircraft: Aircraft) -> String:
	var gun: String = "∞"
	if aircraft.primary_gun != null and aircraft.primary_gun.weapon.ammo > 0:
		gun = str(aircraft.primary_gun.ammo_left)
	var text: String = "Ammo %s" % gun
	if aircraft.missile_launcher != null:
		text += "   Msl %d" % aircraft.missile_launcher.ammo_left
	if aircraft.flare_charges > 0 or aircraft.definition.special_charges > 0:
		text += "   Flr %d" % aircraft.flare_charges
	return text


# --- View state (tests) ---


func clock_text() -> String:
	return _clock.text


func hp_text() -> String:
	return _hp.text


func band_text() -> String:
	return _band.text


func status_ammo_text() -> String:
	return _ammo.text


func radio_text() -> String:
	return _radio_label.text if _radio.visible else ""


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
	var m: Vector4 = safe_margins(
		DisplayServer.window_get_size(), DisplayServer.get_display_safe_area(), _safe.get_viewport_rect().size
	)
	# The safe area is reported for the whole screen; ignore it when the window is not fullscreen.
	if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_FULLSCREEN:
		if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
			m = Vector4.ZERO
	set_safe_margins(m)


func set_safe_margins(m: Vector4) -> void:
	_safe.add_theme_constant_override(&"margin_left", roundi(m.x + EDGE_PAD))
	_safe.add_theme_constant_override(&"margin_top", roundi(m.y + EDGE_PAD))
	_safe.add_theme_constant_override(&"margin_right", roundi(m.z + EDGE_PAD))
	_safe.add_theme_constant_override(&"margin_bottom", roundi(m.w + EDGE_PAD))


func show_message(message: ShowMessageActionDef) -> void:
	_radio_queue.append(message)
	if _radio_left <= 0.0:
		_next_message()


func _next_message() -> void:
	if _radio_queue.is_empty():
		_radio.visible = false
		_radio_left = 0.0
		return
	var message: ShowMessageActionDef = _radio_queue.pop_front()
	_radio_label.text = "%s: %s" % [SPEAKER_KEYS[message.speaker], tr(message.text_key)]
	_radio.visible = true
	_radio_left = message.duration_s


func _refresh_status() -> void:
	if director == null:
		return
	var limit: float = director.time_left()
	var clock: String = format_time(limit if not is_inf(limit) else director.time_s)
	_set_text(_clock, "⏱ %s   %s" % [clock, stars_text(preview_stars(director.objectives()))])
	_set_text(_ammo, ammo_text(player))
	_refresh_prompt()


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
			text += "\n" + TranslationServer.translate(&"TUT_WRONG_BAND") % AltitudeBand.name_of(step.band)
		return text
	return ""


## Recon camera progress of the photo closest to done ("" when no photo is being taken).
static func camera_status(runtimes: Array[ObjectiveRuntime]) -> String:
	var best: float = 0.0
	for runtime: ObjectiveRuntime in runtimes:
		if not runtime.is_active() or not (runtime.def is ReconTargetsDef):
			continue
		var recon: ReconTargetsDef = runtime.def
		for marker: StringName in recon.target_markers:
			if not runtime.photographed.has(marker):
				var held: float = runtime.photo_timers.get(marker, 0.0)
				best = maxf(best, held / recon.photo_time_s)
	if best <= 0.0:
		return ""
	return TranslationServer.translate(&"HUD_CAMERA") % mini(floori(best * 100.0), 99)


func _refresh_prompt() -> void:
	prompt_text = tutorial_prompt(director.objectives())
	if prompt_text == "":
		prompt_text = camera_status(director.objectives())
	_set_text(_prompt, prompt_text)
	_prompt.visible = prompt_text != ""


## Assigns only on change: a new text re-shapes the label.
static func _set_text(label: Label, text: String) -> void:
	if label.text != text:
		label.text = text


func _refresh_hp() -> void:
	var pct: int = roundi(player.health.ratio() * 100.0)
	_hp.text = "HP %d%%" % pct
	_hp_bar.value = pct


func _refresh_band() -> void:
	_band.text = "Band %s" % AltitudeBand.name_of(player.flight.effective_band())


func _rebuild_objectives() -> void:
	objective_lines.clear()
	contacts.objective_points.clear()
	for child: Node in _objectives.get_children():
		child.queue_free()
	for runtime: ObjectiveRuntime in director.objectives():
		if not objective_visible(runtime):
			continue
		var line: String = objective_line(runtime, tr(runtime.def.title_key))
		objective_lines[runtime.def.id] = line
		_objectives.add_child(_label(line, 22))
		if runtime.state == ObjectiveDef.State.ACTIVE:
			for marker_id: StringName in runtime.def.referenced_markers():
				var pos: Vector2 = director.world.marker_position(marker_id)
				if pos != Vector2.INF:
					contacts.objective_points[marker_id] = pos


func _on_objective_state_changed(_id: StringName, _old: ObjectiveDef.State, _new: ObjectiveDef.State) -> void:
	_rebuild_objectives()
	_refresh_status()


func _on_objective_progress(_id: StringName, _progress: int, _goal: int) -> void:
	_rebuild_objectives()


func _on_mission_finished(result: MissionResult) -> void:
	_refresh_status()
	var title: String = "MISSION COMPLETE" if result.succeeded() else "MISSION FAILED"
	_banner.text = (
		"%s\n%s   Kills %d   %s" % [title, stars_text(result.stars), result.kills, format_time(result.time_s)]
	)
	_banner.visible = true


# --- Layout ---


func _build() -> void:
	_indicators = OffscreenIndicators.new()
	_indicators.name = "Indicators"
	add_child(_indicators)
	_lock = LockWarning.new()
	_lock.name = "LockWarning"
	add_child(_lock)
	_safe = MarginContainer.new()
	_safe.name = "SafeArea"
	_safe.set_anchors_preset(Control.PRESET_FULL_RECT)
	_safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_safe)
	var frame: Control = Control.new()
	frame.name = "Frame"
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_safe.add_child(frame)
	_objectives = VBoxContainer.new()
	_objectives.name = "Objectives"
	_objectives.position = Vector2(110, 0)
	frame.add_child(_objectives)
	_clock = _label("", FONT_SIZE)
	_clock.name = "Clock"
	_anchor(_clock, Control.PRESET_TOP_RIGHT, Vector2(-360, 0), Vector2(0, 40))
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	frame.add_child(_clock)
	_radar = RadarView.new()
	_radar.name = "Radar"
	_anchor(_radar, Control.PRESET_CENTER_RIGHT, Vector2(-180, -150), Vector2(0, 30))
	frame.add_child(_radar)
	var status: VBoxContainer = VBoxContainer.new()
	status.name = "Status"
	_anchor(status, Control.PRESET_BOTTOM_RIGHT, Vector2(-640, -150), Vector2(-260, 0))
	frame.add_child(status)
	_hp = _label("", FONT_SIZE)
	_hp_bar = ProgressBar.new()
	_hp_bar.show_percentage = false
	_hp_bar.custom_minimum_size = Vector2(220, 14)
	_band = _label("", FONT_SIZE)
	_ammo = _label("", FONT_SIZE)
	for node: Control in [_hp, _hp_bar, _band, _ammo]:
		status.add_child(node)
	_radio = PanelContainer.new()
	_radio.name = "Radio"
	_anchor(_radio, Control.PRESET_CENTER_BOTTOM, Vector2(-420, -230), Vector2(420, -170))
	_radio_label = _label("", 22)
	_radio_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_radio.add_child(_radio_label)
	_radio.visible = false
	frame.add_child(_radio)
	_banner = _label("", 44)
	_banner.name = "Banner"
	_anchor(_banner, Control.PRESET_CENTER, Vector2(-520, -170), Vector2(520, -30))
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_banner.visible = false
	frame.add_child(_banner)
	_prompt = _label("", 30)
	_prompt.name = "TutorialPrompt"
	_anchor(_prompt, Control.PRESET_CENTER_TOP, Vector2(-520, 110), Vector2(520, 220))
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_prompt.add_theme_color_override(&"font_color", Color(0.949, 0.761, 0.188))
	_prompt.visible = false
	frame.add_child(_prompt)


static func _anchor(control: Control, preset: Control.LayoutPreset, top_left: Vector2, bottom_right: Vector2) -> void:
	control.set_anchors_preset(preset)
	control.offset_left = top_left.x
	control.offset_top = top_left.y
	control.offset_right = bottom_right.x
	control.offset_bottom = bottom_right.y
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE


static func _label(text: String, font_size: int) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_outline_color", OUTLINE)
	label.add_theme_constant_override(&"outline_size", 6)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
