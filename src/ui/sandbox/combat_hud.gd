# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## HUD of the training flights (dogfight and test flight; M8-21): the instruments of the view behind the aircraft with
## the enemies, guns and lives of the fight on the glass panels, the flight time, the kill feed and the banner of the
## end. With touch controls the panels stand around them as in a mission. Read-only view of the `CombatSession` and
## the `DogfightDirector` of the parent sandbox.
class_name CombatHud
extends CanvasLayer

const RATE_HZ: float = 5.0
const EDGE_PAD: float = 16.0
const TOUCH_FEED_LINES: int = 3
const STATUS: String = "res://src/ui/hud/components/hud_%s.tscn"

var session: CombatSession
var director: DogfightDirector
var contacts: HudContacts = HudContacts.new()
var pilot_hud: PilotHud = PilotHud.new()

var _sandbox: FlightSandbox
var _menu: SandboxMenu
var _elapsed: float = 0.0
var _since: float = 0.0
var _objectives: HudObjectiveTracker
var _timer: HudTimer
var _feed: Label
## Right upper corner of the feed.
var _feed_corner: Vector2 = Vector2.ZERO
var _frame: Control
## Beside touch controls: radar in the stick, status panel between stick and buttons.
var _radar: RadarView
var _status: HudStatusPanel
var _hp: HudHealthBar
var _band: HudBandGauge
var _ammo: HudAmmoPanel
var _icons: Array[ObjectiveDef] = [DestroyTargetsDef.new(), DestroyTargetsDef.new(), ProtectAssetDef.new()]

@onready var _banner: Label = $Banner
@onready var _gunsight: HudGunsight = $Gunsight
@onready var _indicators: OffscreenIndicators = $Indicators
@onready var _lock: LockWarning = $LockWarning


func _ready() -> void:
	_banner.visible = false
	_build()
	_sandbox = get_parent() as FlightSandbox
	if _sandbox == null:
		return
	if _sandbox.is_node_ready():
		_bind()
	else:
		_sandbox.ready.connect(_bind, CONNECT_ONE_SHOT)


func _build() -> void:
	add_child(pilot_hud)
	move_child(pilot_hud, _banner.get_index())
	_frame = Control.new()
	_frame.name = "Frame"
	_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_frame)
	_objectives = (load(STATUS % "objective_tracker") as PackedScene).instantiate()
	_timer = (load(STATUS % "timer") as PackedScene).instantiate()
	_radar = (load(STATUS % "radar") as PackedScene).instantiate()
	_radar.compact_mode = true
	_status = HudStatusPanel.new()
	for part: Control in [_objectives, _timer, _radar, _status]:
		_frame.add_child(part)
	_timer.with_stars = false
	_hp = (load(STATUS % "health_bar") as PackedScene).instantiate()
	_band = (load(STATUS % "band_gauge") as PackedScene).instantiate()
	_ammo = (load(STATUS % "ammo_panel") as PackedScene).instantiate()
	_status.add_child(_hp)
	_status.add_child(HudStatusRow.new(_band, _ammo))
	_feed = Label.new()
	_feed.theme_type_variation = UiFlightTheme.PILOT_VALUE
	_feed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_feed.visible = false
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.add_child(_feed)


func _bind() -> void:
	session = _sandbox.combat_session
	director = _sandbox.get_node_or_null(^"DogfightDirector") as DogfightDirector
	session.game_over.connect(_on_game_over)
	session.player_died.connect(_on_player_died)
	session.player_respawned.connect(_on_player_respawned)
	var aircraft: Aircraft = _sandbox.aircraft
	contacts.player = aircraft
	contacts.player_team = aircraft.definition.team
	_radar.contacts = contacts
	if aircraft.definition.radar_range > 0.0:
		_radar.range_m = aircraft.definition.radar_range
		pilot_hud.map.range_m = aircraft.definition.radar_range
	var camera: Camera3D = _sandbox.camera_rig.camera
	_indicators.contacts = contacts
	_indicators.camera = camera
	_gunsight.bind(aircraft, camera)
	_lock.bind(aircraft.combat_target)
	_band.aircraft = aircraft
	pilot_hud.bind(aircraft, contacts, camera, _gunsight)
	if director != null:
		director.setup_done.connect(_take_units, CONNECT_ONE_SHOT)
		_take_units()
	_menu = _sandbox.get_node_or_null(^"SandboxMenu") as SandboxMenu
	if _menu != null:
		_menu.hide_hint()
		_menu.view_changed.connect(_place)
		_menu.controls_changed.connect(_watch_controls)
		_watch_controls()
	get_viewport().size_changed.connect(_place)
	SafeArea.notifier().insets_changed.connect(_place)
	_objectives.sort_children.connect(_place_compass)
	_refresh()
	_place()


## Aircraft and guns of the fight; the director adds them all before the fight starts.
func _take_units() -> void:
	contacts.units.clear()
	for enemy: Aircraft in director.enemies:
		contacts.units.append(enemy)
	for gun: AaGun in director.aa_guns:
		contacts.units.append(gun)


func _process(delta: float) -> void:
	if session == null or session.player == null:
		return
	if not session.is_game_over:
		_elapsed += delta
	_since += delta
	if _since >= 1.0 / RATE_HZ:
		_since = 0.0
		_refresh()


func _refresh() -> void:
	_timer.set_state(MissionHud.format_time(_elapsed), 0)
	_objectives.show_entries(_entries())
	var feed: String = feed_text()
	if _feed.text != feed:
		_feed.text = feed
		_feed.visible = feed != ""
		_place_feed()
	if _status.visible:
		var aircraft: Aircraft = _sandbox.aircraft
		if not is_equal_approx(_hp.ratio, aircraft.health.ratio()):
			_hp.set_ratio(aircraft.health.ratio())
		if _band.band != aircraft.flight.effective_band():
			_band.set_band(aircraft.flight.effective_band())
		var counts: PackedStringArray = HudAmmoPanel.counts_of(aircraft)
		_ammo.set_counts(counts[0], counts[1], counts[2], counts[3])
	var texts: Array[Rect2] = [_objectives.text_rect(), _timer.text_rect()]
	if pilot_hud.has_compass():
		texts.append(pilot_hud.compass_rect())
	_lock.keep_below(texts)
	texts.append(_gunsight.area())
	if pilot_hud.visible and not pilot_hud.compact:
		texts.append_array(pilot_hud.panel_rects())
	_indicators.avoid = texts


## Lines of the panel: enemy aircraft and guns left, lives and kills; without a fight what this flight is for.
func status_lines() -> PackedStringArray:
	if director == null or director.config == null:
		return [tr("TRAINING_FLIGHT")]
	var lines: PackedStringArray = [tr("TRAINING_ENEMIES") % [director.enemies_alive(), director.enemies.size()]]
	if not director.aa_guns.is_empty():
		lines.append(tr("TRAINING_AA") % [director.aa_alive(), director.aa_guns.size()])
	lines.append(tr("TRAINING_LIVES") % [session.lives_left, session.player_kills])
	return lines


func _entries() -> Array[HudObjectiveTracker.Entry]:
	var lines: PackedStringArray = status_lines()
	var entries: Array[HudObjectiveTracker.Entry] = []
	for i: int in lines.size():
		var last: bool = i == lines.size() - 1
		var icon: ObjectiveDef = _icons[2] if last else _icons[i]
		icon.id = StringName("line_%d" % i)
		entries.append(HudObjectiveTracker.Entry.new(icon, ObjectiveDef.State.ACTIVE, lines[i]))
	return entries


func feed_text() -> String:
	var player_id: String = String(CombatSession.unit_id(session.player))
	var lines: PackedStringArray = PackedStringArray()
	var entries: PackedStringArray = session.kill_feed
	if _menu != null and _menu.touch_controls != null:
		# The newest ones end above the label of the gunsight.
		entries = entries.slice(maxi(entries.size() - TOUCH_FEED_LINES, 0))
	for entry: String in entries:
		lines.append(format_feed_line(entry, player_id))
	return "\n".join(lines)


## "killer>victim" → "killer ✕ victim", the player's id shown as "You".
static func format_feed_line(entry: String, player_id: String) -> String:
	var parts: PackedStringArray = entry.split(">", true, 1)
	if parts.size() != 2:
		return entry
	var you: String = TranslationServer.translate("COMBAT_YOU")
	var killer: String = you if parts[0] == player_id else parts[0]
	var victim: String = you if parts[1] == player_id else parts[1]
	return "%s ✕ %s" % [killer, victim]


func is_banner_visible() -> bool:
	return _banner.visible


# --- Layout ---


func _watch_controls() -> void:
	var controls: TouchControls = _menu.touch_controls
	if controls != null and not controls.layout_changed.is_connected(_place):
		controls.layout_changed.connect(_place)
	_place()


func _place() -> void:
	if _sandbox == null or not _sandbox.is_node_ready():
		return
	var touch: TouchControls = _menu.touch_controls if _menu != null else null
	var behind: bool = _menu != null and _menu.is_behind()
	pilot_hud.compact = touch != null
	pilot_hud.visible = touch == null or behind
	_gunsight.sight_distance = PilotHud.SIGHT_DISTANCE if behind else HudGunsight.SIGHT_DISTANCE
	_gunsight.has_label = pilot_hud.visible
	for part: Control in [_radar, _status]:
		part.visible = touch != null
	_objectives.glass = touch == null
	_timer.glass = touch == null
	var insets: Vector4 = SafeArea.insets(get_viewport())
	var view: Vector2 = _frame.size
	var left: float = insets.x + MissionHud.PILOT_LEFT
	var right: float = view.x - insets.z - EDGE_PAD
	var top: float = insets.y + (MissionHud.PILOT_LINES_TOP if touch == null else EDGE_PAD)
	if touch != null:
		var to_frame: Transform2D = touch.get_global_transform_with_canvas()
		var pause: Rect2 = to_frame * HudTouchGeometry.button_rect(touch.layout, TouchLayout.TouchButton.PAUSE)
		if pause.get_center().x < view.x * 0.5:
			left = pause.end.x + EDGE_PAD
		else:
			left = insets.x + EDGE_PAD
			right = pause.position.x - EDGE_PAD
		var dial: Vector2 = Vector2.ONE * touch.layout.radar_radius
		_radar.position = to_frame * (touch.layout.radar_center - dial)
		_radar.size = dial * 2.0
		_status.place_between(_radar.get_rect(), to_frame * HudTouchGeometry.action_cluster_rect(touch.layout))
		_status.offset_bottom = -insets.w - EDGE_PAD
	var compass: float = CompassBand.NARROWEST if touch == null else PilotHud.COMPACT_COMPASS
	var pad: float = HudObjectiveTracker.GLASS_PAD.x * 2.0 if touch == null else 0.0
	_objectives.max_width = (view.x - compass) * 0.5 - left - pad
	_objectives.position = Vector2(left, top)
	_objectives.bleed = top
	var clock: Vector2 = _timer.get_combined_minimum_size()
	var clock_top: float = insets.y + MissionHud.PILOT_CLOCK_TOP
	_timer.size = Vector2(clock.x, MissionHud.PILOT_CLOCK_HEIGHT if touch == null else 44.0)
	_timer.position = Vector2(right - _timer.size.x, clock_top)
	_timer.bleed = view.x - right if touch == null or right > view.x * 0.95 else 0.0
	_timer.bleed_top = clock_top
	var feed_right: float = right
	if touch != null:
		# Beside the throttle lever, which stands under the clock on phones.
		var lever: Rect2 = touch.get_global_transform_with_canvas() * touch.layout.lever_rect
		if lever.get_center().x > view.x * 0.5:
			feed_right = minf(right, lever.position.x - EDGE_PAD)
	_feed_corner = Vector2(feed_right, _timer.position.y + maxf(_timer.size.y, clock.y) + EDGE_PAD)
	_place_feed()
	_place_compass()


## The feed is as wide as its text and grows to the left.
func _place_feed() -> void:
	_feed.size = _feed.get_combined_minimum_size()
	_feed.position = _feed_corner - Vector2(_feed.size.x, 0.0)


## Compass between the panels; without room for it the edge arrows show the directions.
func _place_compass() -> void:
	var insets: Vector4 = SafeArea.insets(get_viewport())
	var lines: Rect2 = _objectives.text_rect()
	var clock: Rect2 = _timer.text_rect()
	pilot_hud.place(insets, lines.end.x, clock.position.x)
	# From above most of what the compass shows lies off the screen: the arrows help there.
	_indicators.edge_arrows = not (pilot_hud.has_compass() and _menu != null and _menu.is_behind())


func _on_player_died(_lives_left: int) -> void:
	if not session.is_game_over:
		_banner.text = tr("COMBAT_SHOT_DOWN")
		_banner.visible = true


func _on_player_respawned(_lives_left: int) -> void:
	_banner.visible = false


func _on_game_over() -> void:
	_banner.text = tr("COMBAT_GAME_OVER") % session.player_kills
	_banner.visible = true
