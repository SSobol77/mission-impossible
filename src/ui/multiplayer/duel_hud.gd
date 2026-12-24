# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## HUD of one duel match: score, time left, latency, connection trouble, own aircraft status, radar,
## gunsight, off-screen indicator and lock warning, built from the mission HUD components (M3-12). A new one
## is created for every match, because every match has new aircraft.
class_name DuelHud
extends CanvasLayer

const COMPONENTS: String = "res://src/ui/hud/components/"
const STATUS_HZ: float = 10.0
const EDGE_PAD: float = 16.0
const RADAR_SIZE: float = 180.0
## Round trip above which the latency is shown as a warning (docs/12 §3.2).
const LATENCY_WARNING_MS: float = 150.0

var game: DuelGame
var touch_controls: TouchControls

var _player: Aircraft
var _contacts: HudContacts = HudContacts.new()
var _since: float = 0.0
var _out_of_bounds: bool = false
var _safe: SafeAreaMargin
var _frame: Control
var _own_score: Label
var _peer_score: Label
var _clock: Label
var _latency: Label
var _notice: Label
var _top: VBoxContainer
var _status: VBoxContainer
var _status_row: HudStatusRow
var _hp: HudHealthBar
var _band: HudBandGauge
var _ammo: HudAmmoPanel
var _warning: HudWarningBanner
var _radar: RadarView
var _indicators: OffscreenIndicators
var _lock: LockWarning
var _gunsight: HudGunsight


func _init(p_game: DuelGame) -> void:
	game = p_game


func _ready() -> void:
	_build()
	_player = game.local_aircraft()
	_contacts.player = _player
	_contacts.player_team = _player.definition.team
	_contacts.units = [game.world.opponent_of(_player)]
	_radar.contacts = _contacts
	if _player.definition.radar_range > 0.0:
		_radar.range_m = _player.definition.radar_range
	_indicators.contacts = _contacts
	_indicators.camera = game.camera_rig.camera
	_lock.bind(_player.combat_target)
	_gunsight.bind(_player, game.camera_rig.camera)
	_band.aircraft = _player
	_player.out_of_bounds_warning.connect(func(active: bool) -> void: _out_of_bounds = active)
	_refresh()


func _process(delta: float) -> void:
	_since += delta
	if _since >= 1.0 / STATUS_HZ:
		_since = 0.0
		_refresh()


## Lays the radar and the status panel around the on-screen buttons; null = keyboard or gamepad.
func set_touch_controls(controls: TouchControls) -> void:
	touch_controls = controls
	if controls != null:
		controls.layout_changed.connect(_place_around_touch)
	_place_around_touch()


func score_text() -> String:
	return "%s : %s" % [_own_score.text, _peer_score.text]


func notice_text() -> String:
	return _notice.text if _notice.visible else ""


func latency_text() -> String:
	return _latency.text


func _refresh() -> void:
	var score: Vector2i = game.score()
	var is_blue: bool = game.local_team() == Team.Faction.BLUE
	var own: int = score.x if is_blue else score.y
	var peer: int = score.y if is_blue else score.x
	_own_score.text = "%s  %d" % [tr("MP_YOU"), own]
	_peer_score.text = "%d  %s" % [peer, DuelIdentity.call_sign_name(game.session.peer_call_sign)]
	_clock.text = MissionHud.format_time(ceilf(game.seconds_left()))
	var latency: float = game.session.round_trip_ms
	_latency.text = tr("MP_LATENCY") % roundi(latency)
	_latency.modulate = UiTheme.DANGER if latency > LATENCY_WARNING_MS else Color.WHITE
	_hp.set_ratio(_player.health.ratio())
	_band.set_band(_player.flight.effective_band())
	var counts: PackedStringArray = HudAmmoPanel.counts_of(_player)
	_ammo.set_counts(counts[0], counts[1], counts[2], counts[3])
	_ammo.set_mark(false, 1.0)
	var is_down: bool = _player.is_destroyed()
	var missile: bool = _player.combat_target.incoming_missiles > 0
	var low_hp: bool = _hp.is_low() and not is_down
	_warning.set_warning(HudWarningBanner.most_urgent(missile, low_hp, _out_of_bounds))
	_notice.visible = is_down or game.session.in_trouble
	_notice.text = tr("MP_TROUBLE") if game.session.in_trouble else tr("MP_RESPAWN")
	_lock.keep_below([_top.get_global_rect()])
	_indicators.avoid = [_top.get_global_rect(), _gunsight.area(), _lock.label_rect()]


func _place_around_touch() -> void:
	_status_row.side_by_side = touch_controls != null
	if touch_controls == null:
		_radar.compact_mode = false
		_anchor(
			_radar,
			Control.PRESET_CENTER_RIGHT,
			Vector2(-RADAR_SIZE, -60.0 - RADAR_SIZE * 0.5),
			Vector2(0.0, -60.0 + RADAR_SIZE * 0.5)
		)
		var width: float = MissionHud.STATUS_SIZE.x
		_anchor(_status, Control.PRESET_BOTTOM_RIGHT, Vector2(-width, -MissionHud.STATUS_SIZE.y), Vector2.ZERO)
		return
	var layout: TouchLayout = touch_controls.layout
	var to_frame: Transform2D = (
		_frame.get_global_transform_with_canvas().affine_inverse() * touch_controls.get_global_transform_with_canvas()
	)
	var radius: Vector2 = Vector2.ONE * layout.radar_radius
	_radar.compact_mode = true
	_anchor(
		_radar,
		Control.PRESET_TOP_LEFT,
		to_frame * (layout.radar_center - radius),
		to_frame * (layout.radar_center + radius)
	)
	var cluster: Rect2 = to_frame * HudTouchGeometry.action_cluster_rect(layout)
	var beside: Rect2 = HudTouchGeometry.status_rect_beside(cluster, _frame.size, MissionHud.STATUS_SIZE, EDGE_PAD)
	_status.grow_horizontal = HudTouchGeometry.growth_beside(cluster, _frame.size)
	_anchor(_status, Control.PRESET_BOTTOM_LEFT, Vector2(beside.position.x, -beside.size.y), Vector2(beside.end.x, 0.0))


func _build() -> void:
	_indicators = _component("hud_offscreen_indicators")
	add_child(_indicators)
	_lock = _component("hud_lock_warning")
	add_child(_lock)
	_gunsight = _component("hud_gunsight")
	add_child(_gunsight)
	_safe = SafeAreaMargin.new()
	_safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_safe)
	_frame = Control.new()
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_safe.add_child(_frame)
	_build_top()
	_radar = _component("hud_radar")
	_frame.add_child(_radar)
	_status = VBoxContainer.new()
	_status.alignment = BoxContainer.ALIGNMENT_END
	_status.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_frame.add_child(_status)
	_hp = _component("hud_health_bar")
	_band = _component("hud_band_gauge")
	_ammo = _component("hud_ammo_panel")
	_status_row = HudStatusRow.new(_band, _ammo)
	for node: Control in [_hp, _status_row]:
		_status.add_child(node)
	_place_around_touch()
	_frame.item_rect_changed.connect(_place_around_touch)


## Score, clock and latency in one line at the top; warnings and notices below it.
func _build_top() -> void:
	_top = VBoxContainer.new()
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_top.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_frame.add_child(_top)
	var line: HBoxContainer = UiKit.hbox()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	_top.add_child(line)
	_own_score = _label(UiTheme.HUD)
	_clock = _label(UiTheme.HUD)
	_peer_score = _label(UiTheme.HUD)
	_latency = _label(UiTheme.HUD_SMALL)
	for label: Label in [_own_score, _clock, _peer_score, _latency]:
		line.add_child(label)
	_warning = _component("hud_warning_banner")
	_top.add_child(_warning)
	_notice = _label(UiTheme.HUD_PROMPT)
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.visible = false
	_top.add_child(_notice)


static func _label(variation: StringName) -> Label:
	var label: Label = UiKit.label("", variation)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


static func _component(file: String) -> Node:
	var scene: PackedScene = load(COMPONENTS + file + ".tscn")
	return scene.instantiate()


static func _anchor(control: Control, preset: Control.LayoutPreset, top_left: Vector2, bottom_right: Vector2) -> void:
	control.set_anchors_preset(preset)
	control.offset_left = top_left.x
	control.offset_top = top_left.y
	control.offset_right = bottom_right.x
	control.offset_bottom = bottom_right.y
