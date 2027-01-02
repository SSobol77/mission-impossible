# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Glass status panel at the lower edge of the view behind the aircraft (M8-21): health, altitude band and height,
## airspeed and weapons. In the slim version (M8-111) it stands under the radar and gives the weapons away
## (`become_slim`).
## Reads the aircraft ten times a second; labels change only with their rounded values.
class_name PilotStatus
extends PanelContainer

const WIDTH: float = 420.0
const RATE_HZ: float = 10.0
const KMH: float = 3.6
const ICON: float = 28.0
const BAND_CELL: Vector2 = Vector2(28.0, 17.0)

var aircraft: Aircraft
var health_bar: HudHealthBar
var ammo: HudAmmoPanel

var _band_gauge: Control
var _band: Label
var _height: Label
var _speed: Label
var _level: float = 1.0
var _batch: TriangleBatch = TriangleBatch.new()
var _since: float = 1.0


func _init() -> void:
	name = "PilotStatus"
	theme_type_variation = UiFlightTheme.GLASS_BOTTOM
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size.x = WIDTH


func _ready() -> void:
	var column: VBoxContainer = VBoxContainer.new()
	column.theme_type_variation = UiFlightTheme.LINES
	add_child(column)
	health_bar = HudHealthBar.new()
	health_bar.framed = false
	column.add_child(health_bar)
	var middle: HBoxContainer = HBoxContainer.new()
	middle.theme_type_variation = UiTheme.MENU_ROW
	column.add_child(middle)
	_band_gauge = Control.new()
	_band_gauge.custom_minimum_size = Vector2(BAND_CELL.x, BAND_CELL.y * 3.0 + 8.0)
	_band_gauge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_band_gauge.draw.connect(_draw_band)
	middle.add_child(_band_gauge)
	var lines: VBoxContainer = VBoxContainer.new()
	lines.theme_type_variation = UiFlightTheme.LINES
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.add_child(lines)
	_band = _label(UiFlightTheme.PILOT_VALUE)
	lines.add_child(_band)
	var rule: HSeparator = HSeparator.new()
	rule.theme_type_variation = UiFlightTheme.RULE
	lines.add_child(rule)
	var numbers: HBoxContainer = HBoxContainer.new()
	lines.add_child(numbers)
	_height = _label(UiFlightTheme.PILOT_VALUE)
	_height.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	numbers.add_child(_height)
	_speed = _label(UiFlightTheme.PILOT_VALUE)
	numbers.add_child(_speed)
	ammo = HudAmmoPanel.new()
	ammo.icon_size = Vector2.ONE * ICON
	ammo.count_variation = UiFlightTheme.PILOT_VALUE
	column.add_child(ammo)
	for node: Node in find_children("*", "Control", true, false):
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE


## Lower panel for the column under the radar: HP beside its bar, no weapons. Returns the weapons for another panel.
func become_slim(width: float) -> HudAmmoPanel:
	theme_type_variation = UiFlightTheme.GLASS
	custom_minimum_size.x = width
	health_bar.beside = true
	ammo.get_parent().remove_child(ammo)
	return ammo


func _process(delta: float) -> void:
	_since += delta
	if aircraft == null or _since < 1.0 / RATE_HZ:
		return
	_since = 0.0
	refresh()


func refresh() -> void:
	var ratio: float = aircraft.health.ratio()
	if not is_equal_approx(ratio, health_bar.ratio):
		health_bar.set_ratio(ratio)
	var metres: float = aircraft.flight.position.y
	var is_at_top: bool = (
		SlimBuild.has_new_flight() and HighAir.of(aircraft.definition).fade(aircraft.flight.position.y) > 0.0
	)
	var band: String = tr("HUD_BAND") % HudBandGauge.band_name(aircraft.flight.effective_band())
	_set_text(_band, tr("HUD_CEILING") if is_at_top else band)
	_set_text(_height, tr("HUD_HEIGHT") % (roundi(metres / 10.0) * 10))
	_set_text(_speed, tr("HUD_SPEED") % (roundi(aircraft.flight.speed * KMH / 5.0) * 5))
	var level: float = snappedf(HudBandGauge.level_of(metres, aircraft.flight.bands), 0.05)
	if not is_equal_approx(level, _level):
		_level = level
		_band_gauge.queue_redraw()
	var counts: PackedStringArray = HudAmmoPanel.counts_of(aircraft)
	ammo.set_counts(counts[0], counts[1], counts[2], counts[3])
	var mark: MarkAbility = aircraft.mark_ability
	ammo.set_mark(mark != null and not aircraft.is_destroyed(), mark.cooldown_ratio() if mark != null else 1.0)


func band_text() -> String:
	return _band.text


func height_text() -> String:
	return _height.text


func speed_text() -> String:
	return _speed.text


static func _label(variation: StringName) -> Label:
	var label: Label = Label.new()
	label.theme_type_variation = variation
	return label


static func _set_text(label: Label, text: String) -> void:
	if label.text != text:
		label.text = text


## Frame with the three bands; the lit cell stands at the height of the aircraft.
func _draw_band() -> void:
	var frame: Rect2 = Rect2(Vector2.ZERO, _band_gauge.custom_minimum_size)
	_batch.clear()
	_batch.add_rect(frame, Color(UiTheme.INK, 0.4))
	_batch.add_rect_outline(frame, 1.5, Color(UiFlightTheme.CYAN, 0.6))
	for i: int in 3:
		var y: float = 3.0 + i * (BAND_CELL.y + 1.0) + BAND_CELL.y * 0.5
		_batch.add_rect(Rect2(8.0, y - 4.0, BAND_CELL.x - 16.0, 1.5), Color(UiFlightTheme.WHITE, 0.6))
		_batch.add_rect(Rect2(8.0, y + 3.0, BAND_CELL.x - 16.0, 1.5), Color(UiFlightTheme.WHITE, 0.6))
	var top: float = 3.0 + (2.0 - _level) * (BAND_CELL.y + 1.0)
	_batch.add_rect(Rect2(2.0, top, BAND_CELL.x - 4.0, BAND_CELL.y), UiFlightTheme.CYAN)
	for line: int in 3:
		_batch.add_rect(Rect2(5.0, top + 3.5 + line * 4.5, BAND_CELL.x - 10.0, 1.5), Color(UiFlightTheme.DARK, 0.7))
	_batch.submit(_band_gauge)
