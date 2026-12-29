# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Ladder and target label around the gunsight of the view behind the aircraft (M8-21). The ladder moves with the climb
## angle (one step = 5 degrees). The label names what the aircraft can do now (recon camera, missiles, bombs or guns)
## and the framed target. Without one it names the next task of the mission in another colour, never as a target: the
## nearest unit to destroy, or the nearest objective by its number.
## The part is drawn around its own origin and only moved, so it is redrawn when a text or the angle changes.
class_name SightLabel
extends Control

const RATE_HZ: float = 10.0
const FONT_SIZE: int = 21
## Text size on a phone.
const SMALL_FONT_SIZE: int = 16
const REACH: float = 133.0
const GAP: float = 40.0
const STEP: float = 18.0
const STEP_DEG: float = 5.0
const ARM_LEFT: float = -126.0
const TEXT_LEFT: float = 70.0
const LABEL_WIDTH: float = 420.0

var contacts: HudContacts
var gunsight: HudGunsight
## Numbers and names of the framed targets, so that the label names the frame.
var marks: TargetMarks
## Returns the weapon that the fire button fires (`DeviceInputSource.Weapon`), -1 = each has its own button.
var armed: Callable = func() -> int: return -1
## Hidden while the radio box of a phone covers the place of the label.
var muted: bool = false
## Progress of the photograph being taken, 0..1 (0 = none).
var photo_progress: float = 0.0
## Size of the ladder and the bracket; the texts keep theirs.
var lines_scale: float = 1.0:
	set(value):
		lines_scale = value
		queue_redraw()
var text_size: int = FONT_SIZE:
	set(value):
		text_size = value
		queue_redraw()
var state_line: String = ""
var target_line: String = ""
## What the target line names; a place to photograph is written in its colour.
var target_kind: HudContacts.Kind = HudContacts.Kind.ENEMY
## The target line names a task of the mission, nothing is aimed at.
var is_task: bool = false

var _texts: TextCache
var _batch: TriangleBatch = TriangleBatch.new()
var _since: float = 1.0
var _shift: float = 0.0
var _draw_usec: int = 0


func _init() -> void:
	name = "SightLabel"
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_texts = TextCache.new(get_theme_font(&"font", UiFlightTheme.VALUE))


func take_draw_usec() -> int:
	var spent: int = _draw_usec
	_draw_usec = 0
	return spent


func _process(delta: float) -> void:
	if gunsight == null or contacts == null:
		return
	var t0: int = Time.get_ticks_usec()
	visible = gunsight.is_active and not muted
	if visible:
		position = gunsight.reticle_point.round()
		_since += delta
		if _since >= 1.0 / RATE_HZ:
			_since = 0.0
			refresh()
	_draw_usec += Time.get_ticks_usec() - t0


## Canvas rectangle of the two lines, which tags and edge arrows keep clear of; empty while hidden.
func area() -> Rect2:
	if not is_visible_in_tree() or _texts == null:
		return Rect2()
	var width: float = _texts.line(state_line, text_size).get_size().x
	if target_line != "":
		width = maxf(width, minf(_texts.line(target_line, text_size).get_size().x, LABEL_WIDTH))
	return Rect2(global_position + Vector2(_text_left(), -30.0), Vector2(width + 20.0, 60.0))


func refresh() -> void:
	var aircraft: Aircraft = contacts.player
	var weapon: int = armed.call()
	var state: String = state_text(aircraft, photo_progress, weapon)
	var target: String = _target_text(aircraft)
	var shift: float = roundf(fposmod(aircraft.flight.pitch / STEP_DEG, 1.0) * STEP)
	if state == state_line and target == target_line and is_equal_approx(shift, _shift):
		return
	state_line = state
	target_line = target
	_shift = shift
	queue_redraw()


## What the fire button does now; with a button for each weapon what the aircraft is ready for: camera of a scout, else
## missiles, bombs, guns.
static func state_text(aircraft: Aircraft, progress: float, weapon: int = -1) -> String:
	if progress > 0.0:
		return TranslationServer.translate(&"HUD_CAMERA") % mini(floori(progress * 100.0), 99)
	if weapon == DeviceInputSource.Weapon.GUNS and PilotSwitches.carried(aircraft).size() > 1:
		return TranslationServer.translate(&"SIGHT_GUNS")
	if aircraft.definition.special_ability_id == Aircraft.RECON_CAMERA_ABILITY:
		return TranslationServer.translate(&"SIGHT_CAMERA")
	var launcher: MissileLauncher = aircraft.missile_launcher
	if launcher != null and launcher.ammo_left > 0:
		return _missile_text(launcher.tracker, aircraft)
	if aircraft.bomb_bay != null and aircraft.bomb_bay.ammo_left > 0:
		return TranslationServer.translate(&"SIGHT_BOMBS") % aircraft.bomb_bay.ammo_left
	return TranslationServer.translate(&"SIGHT_GUNS")


static func _missile_text(tracker: LockOnTracker, aircraft: Aircraft) -> String:
	if tracker.is_locked:
		return TranslationServer.translate(&"SIGHT_MISSILES_LOCKED")
	if tracker.candidate != null:
		return TranslationServer.translate(&"SIGHT_MISSILES_LOCKING") % roundi(tracker.progress_ratio() * 100)
	var chosen: CombatTarget = aircraft.targeting.target if aircraft.targeting != null else null
	if chosen != null and chosen.is_ground and not tracker.weapon.hits_ground:
		return TranslationServer.translate(&"SIGHT_MISSILES_AIR_ONLY")
	return TranslationServer.translate(&"SIGHT_MISSILES")


## Player-facing name of a target; "" when its definition has none.
static func name_of(target: CombatTarget) -> String:
	var unit: Node = target.health.get_parent() if is_instance_valid(target.health) else null
	var def: Resource = unit.get(&"definition") if unit != null else null
	if def == null or not def.get(&"name_key") is StringName:
		return ""
	var key: StringName = def.get(&"name_key")
	return TranslationServer.translate(key) if key != &"" else ""


func _target_text(aircraft: Aircraft) -> String:
	target_kind = HudContacts.Kind.ENEMY
	is_task = false
	var chosen: CombatTarget = aircraft.targeting.target if aircraft.targeting != null else null
	if chosen != null and marks != null:
		var at: Vector3 = TargetMarks.place_of(chosen, 1.0)
		var range_text: String = OffscreenIndicators.distance_text(aircraft.flight.position.distance_to(at))
		return tr("SIGHT_TARGET") % [marks.name_of(chosen), range_text]
	if gunsight.sight.status != GunSight.Status.NO_TARGET and gunsight.sight.target != null:
		var title: String = name_of(gunsight.sight.target)
		var away: String = OffscreenIndicators.distance_text(gunsight.sight.distance)
		return tr("SIGHT_TARGET") % [title, away] if title != "" else ""
	is_task = true
	var origin: Vector2 = Vector2(aircraft.flight.position.x, aircraft.flight.position.z)
	if not contacts.objective_units.is_empty():
		var wanted: Node3D = contacts.objective_units[0]
		var place: Vector3 = HudContacts.unit_position(wanted)
		var target: CombatTarget = wanted.get(&"combat_target")
		var unit_name: String = marks.name_of(target) if marks != null and target != null else name_of(target)
		if unit_name != "":
			var far: float = origin.distance_to(Vector2(place.x, place.z))
			return tr("SIGHT_TASK") % [unit_name, OffscreenIndicators.distance_text(far)]
	var nearest: float = INF
	var found: StringName = &""
	for id: StringName in contacts.objective_points:
		var distance: float = origin.distance_to(contacts.objective_points[id])
		if distance < nearest:
			nearest = distance
			found = id
	if found == &"":
		return ""
	target_kind = contacts.point_kind(found)
	var number: int = contacts.point_numbers.get(found, contacts.objective_points.keys().find(found) + 1)
	var line: String = "SIGHT_PHOTO_POINT" if target_kind == HudContacts.Kind.PHOTO else "SIGHT_POINT"
	return tr(line) % [number, OffscreenIndicators.distance_text(nearest)]


func _draw() -> void:
	var t0: int = Time.get_ticks_usec()
	_batch.clear()
	_add_lines(Color(UiFlightTheme.DARK, 0.5), 4.5)
	_add_lines(Color(UiFlightTheme.WHITE, 0.9), 2.0)
	_batch.submit(self)
	var room: float = minf(LABEL_WIDTH, get_viewport_rect().size.x)
	var height: float = _texts.line(state_line, text_size).get_size().y
	_texts.draw(self, state_line, text_size, Vector2(_text_left() + 14.0, -height - 1.0), UiFlightTheme.WHITE)
	if target_line != "":
		var font_size: int = text_size
		while font_size > 14 and _texts.line(target_line, font_size).get_size().x > room:
			font_size -= 1
		_texts.draw(self, target_line, font_size, Vector2(_text_left() + 14.0, 1.0), _target_color())
	_draw_usec += Time.get_ticks_usec() - t0


func _target_color() -> Color:
	if target_kind == HudContacts.Kind.PHOTO:
		return HudContacts.color(target_kind).lightened(0.35)
	return UiFlightTheme.WHITE if is_task else UiFlightTheme.GOLD


## The ring of the gunsight keeps its size, so the lines around it start at the same place.
func _text_left() -> float:
	return maxf(TEXT_LEFT * lines_scale, HudGunsight.LOCK_RADIUS + 9.0)


func _add_lines(color: Color, width: float) -> void:
	var reach: float = REACH * lines_scale
	for side: float in [-1.0, 1.0]:
		_batch.add_polyline([Vector2(0.0, side * GAP), Vector2(0.0, side * reach)], width, color)
	var step: float = STEP * lines_scale
	var first: int = -ceili(REACH / STEP)
	for i: int in range(first, -first + 1):
		var y: float = i * step + _shift * lines_scale
		if absf(y) < GAP or absf(y) > reach:
			continue
		var half: float = (13.0 if i % 3 == 0 else 6.0) * lines_scale
		_batch.add_polyline([Vector2(-half, y), Vector2(half, y)], width, color)
	var arm: float = minf(ARM_LEFT * lines_scale, -GAP - 20.0)
	_batch.add_polyline([Vector2(arm, 0.0), Vector2(-GAP - 6.0, 0.0)], width, color)
	for x: float in [arm, arm - 16.0 * lines_scale]:
		_batch.add_polyline([Vector2(x, -11.0), Vector2(x, 11.0)], width, color)
	# Bracket of the label with the line to the reticle.
	var left: float = _text_left()
	var bracket: PackedVector2Array = [
		Vector2(left + 7.0, -30.0), Vector2(left, -24.0), Vector2(left, 24.0), Vector2(left + 7.0, 30.0)
	]
	_batch.add_polyline(bracket, width, color)
	_batch.add_polyline([Vector2(GAP, 0.0), Vector2(left, 0.0)], width, color)
