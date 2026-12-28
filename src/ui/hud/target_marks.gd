# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Marks of the hostile targets on screen (M8-73, docs/06-controls-ux.md §2): a corner frame around the target, a
## coloured tag with its kind, its number and its remaining strength in percent, and a health bar as soon as it is
## damaged. Aircraft, ground sites and the vehicles of a ground battle are marked alike.
##
## - Marked is what the radar of the aircraft reaches, and every unit the mission wants destroyed at any distance.
## - A target keeps its number and its colour while it lives. Red = the mission wants it destroyed; blue is left to the
##   places to photograph (`PhotoMark`).
## - The target of the pilot (`TargetSelector`, M8-79) has a full, strong frame and always its tag; the others
##   have thin corners, and only the MOST_TAGS most important ones a tag, so that it is plain what is aimed at.
## - A tag stands above its frame, below it when that place is taken, and is left out when both are.
## Presentation only. `OffscreenIndicators` calls `refresh` ten times a second and `add` once per frame.
class_name TargetMarks
extends RefCounted

const COLOR_WANTED: Color = Color(0.97, 0.43, 0.37)
const COLORS: Array[Color] = [
	Color(0.98, 0.73, 0.2), Color(0.38, 0.85, 0.4), Color(0.98, 0.54, 0.76), Color(0.76, 0.66, 0.98)
]
const BAR_GOOD: Color = Color(0.36, 0.86, 0.38)
const BAR_HURT: Color = Color(0.98, 0.76, 0.2)
const BAR_POOR: Color = Color(0.95, 0.27, 0.2)
const HURT: float = 0.6
const POOR: float = 0.3
## Most marks at a time, on a computer or tablet and on a phone.
const MOST: int = 8
const MOST_SMALL: int = 5
const MOST_TAGS: int = 2
## Opacity of the marks of targets that are not aimed at.
const BACKGROUND: float = 0.6
const FONT_SIZE: int = 18
const SMALL_FONT_SIZE: int = 15
const TAG_PAD: Vector2 = Vector2(9.0, 2.0)
const GAP: float = 5.0
const BAR_HEIGHT: float = 7.0
const BAR_NARROWEST: float = 46.0
## Half side of a frame: smallest, largest, and the step in which it grows (the shapes are kept).
const HALF_MIN: float = 14.0
const HALF_MAX: float = 78.0
const HALF_STEP: float = 2.0
## Room between the hull of a target and its frame.
const HALF_SHARE: float = 1.25
## Middle of a ground target above the ground.
const GROUND_MIDDLE_M: float = 1.5
const KINDS: Dictionary[GroundUnitDef.Kind, StringName] = {
	GroundUnitDef.Kind.AA_GUN: &"TARGET_AA_GUN",
	GroundUnitDef.Kind.SAM: &"TARGET_SAM",
	GroundUnitDef.Kind.RADAR: &"TARGET_RADAR",
	GroundUnitDef.Kind.TANK: &"TARGET_TANK",
	GroundUnitDef.Kind.TRUCK: &"TARGET_TRUCK",
	GroundUnitDef.Kind.STRUCTURE: &"TARGET_BUILDING",
}
const ROLES: Dictionary[AircraftDef.Role, StringName] = {
	AircraftDef.Role.SCOUT: &"TARGET_SCOUT",
	AircraftDef.Role.FIGHTER: &"TARGET_FIGHTER",
	AircraftDef.Role.BOMBER: &"TARGET_BOMBER",
	AircraftDef.Role.DRONE: &"TARGET_DRONE",
}


## One known target.
class Mark:
	var target: CombatTarget
	var kind_key: StringName
	var number: int = 0
	var is_wanted: bool = false
	## The weapons of the pilot aim at it.
	var is_aimed: bool = false
	var color: Color
	## State of the last frame (tests): frame, tag (empty = left out) and health bar (empty = undamaged) on screen.
	var frame: Rect2 = Rect2()
	var tag: Rect2 = Rect2()
	var bar: Rect2 = Rect2()

	func ratio() -> float:
		return target.health.ratio() if target.is_alive() else 0.0

	## "Tank 3"
	func label() -> String:
		return "%s %d" % [TranslationServer.translate(kind_key), number]

	func title() -> String:
		return label() + " · "

	## Rounded up, so that a living target never reads 0 % and a scratched one never 100 %.
	func percent() -> String:
		var share: float = ratio()
		return "%d%%" % clampi(ceili(share * 100.0), 1, 99 if share < 1.0 else 100)


var contacts: HudContacts
var camera: Camera3D
## Marks drawn in the last frame, the most important first.
var shown: Array[Mark] = []

var _known: Dictionary[CombatTarget, Mark] = {}
var _chosen: Array[Mark] = []
## Frame of each half side, colour and strength around the origin.
var _frames: Dictionary[Vector3i, TriangleBatch] = {}


## Chooses the targets to mark: those of the mission first, then damaged ones, then the nearest.
func refresh(view: Vector2) -> void:
	_chosen.clear()
	var player: Aircraft = contacts.player
	if player.projectile_pool == null:
		return
	var from: Vector3 = player.flight.position
	var reach: float = player.definition.radar_range * WeatherState.radar_factor()
	var screen: Rect2 = Rect2(Vector2.ZERO, view)
	var ranks: Dictionary[Mark, float] = {}
	var living: Dictionary[CombatTarget, bool] = {}
	for target: CombatTarget in player.projectile_pool.targets():
		if not target.is_alive() or not Team.is_hostile(contacts.player_team, target.team()):
			continue
		living[target] = true
		var unit: Node3D = target.health.get_parent() as Node3D
		var wanted: bool = unit != null and contacts.wanted_units.has(unit)
		var place: Vector3 = place_of(target, 1.0)
		var distance: float = Vector2(place.x - from.x, place.z - from.z).length()
		if not wanted and distance > reach:
			continue
		if camera.is_position_behind(place) or not screen.has_point(camera.unproject_position(place)):
			continue
		var mark: Mark = _mark_of(target)
		mark.is_wanted = wanted
		mark.color = COLOR_WANTED if wanted else COLORS[(mark.number - 1) % COLORS.size()]
		mark.is_aimed = player.targeting != null and player.targeting.target == target
		ranks[mark] = (
			-1.0 if mark.is_aimed else distance + (0.0 if wanted else 1e5) + (0.0 if mark.ratio() < 1.0 else 1e4)
		)
		_chosen.append(mark)
	for target: CombatTarget in _known.keys():
		if not living.has(target):
			_known.erase(target)
	_chosen.sort_custom(func(a: Mark, b: Mark) -> bool: return ranks[a] < ranks[b])
	_chosen.resize(mini(_chosen.size(), MOST_SMALL if UiScreenTheme.is_compact(view) else MOST))


## Name and number of a target, the same as on its tag.
func name_of(target: CombatTarget) -> String:
	return _mark_of(target).label()


## True when `unit` has a mark in this frame.
func has_mark(unit: Node3D) -> bool:
	var target: CombatTarget = unit.get(&"combat_target")
	for mark: Mark in shown:
		if mark.target == target:
			return true
	return false


## Adds the shapes of all marks to `batch` and their texts to `texts` as [TextLine, position, colour]. Tags keep clear
## of `obstacles` and of each other.
func add(batch: TriangleBatch, texts: Array[Array], lines: TextCache, view: Vector2, obstacles: Array[Rect2]) -> void:
	shown.clear()
	var screen: Rect2 = Rect2(Vector2.ZERO, view)
	var fraction: float = Engine.get_physics_interpolation_fraction()
	for mark: Mark in _chosen:
		if not mark.target.is_alive():
			continue
		var place: Vector3 = place_of(mark.target, fraction)
		if camera.is_position_behind(place):
			continue
		var at: Vector2 = camera.unproject_position(place)
		if not screen.has_point(at):
			continue
		var half: float = _half_of(mark.target, place, at)
		mark.frame = Rect2(at - Vector2.ONE * half, Vector2.ONE * half * 2.0)
		shown.append(mark)
	# Frames first: no tag may cover the frame of another target.
	var taken: Array[Rect2] = obstacles.duplicate()
	for mark: Mark in shown:
		taken.append(mark.frame)
	var font_size: int = SMALL_FONT_SIZE if UiScreenTheme.is_compact(view) else FONT_SIZE
	font_size = roundi(font_size * Accessibility.text_scale)
	var tags: int = 0
	for mark: Mark in shown:
		batch.add_shape(_frame_shape(mark.frame.size.x * 0.5, mark.color, mark.is_aimed), mark.frame.get_center())
		_add_bar(batch, mark)
		mark.tag = Rect2()
		if mark.is_aimed or tags < MOST_TAGS:
			tags += 1
			_add_tag(batch, texts, lines, mark, font_size, screen, taken)


static func place_of(target: CombatTarget, fraction: float) -> Vector3:
	var ground: Vector2 = target.previous_ground_pos.lerp(target.ground_pos, fraction)
	if target.is_ground:
		return Vector3(ground.x, target.ground_height + GROUND_MIDDLE_M, ground.y)
	var height: float = 0.0 if is_nan(target.height) else target.height
	var before: float = height if is_nan(target.previous_height) else target.previous_height
	return Vector3(ground.x, lerpf(before, height, fraction), ground.y)


## Translation key of the short name of a target.
static func kind_key_of(target: CombatTarget) -> StringName:
	var unit: Node = target.health.get_parent()
	var def: Resource = null
	if unit is GroundBattle:
		def = (unit as GroundBattle).def_of(target.health)
	elif unit != null:
		def = unit.get(&"definition")
	if def is GroundUnitDef:
		return KINDS[(def as GroundUnitDef).kind]
	if def is AircraftDef:
		return ROLES[(def as AircraftDef).role]
	return &"TARGET_BUILDING" if target.is_ground else &"TARGET_FIGHTER"


static func bar_color(ratio: float) -> Color:
	if ratio > HURT:
		return BAR_GOOD
	return BAR_HURT if ratio > POOR else BAR_POOR


## The known mark of `target`, or a new one with the lowest free number of its kind.
func _mark_of(target: CombatTarget) -> Mark:
	var mark: Mark = _known.get(target, null)
	if mark != null:
		return mark
	mark = Mark.new()
	mark.target = target
	mark.kind_key = kind_key_of(target)
	var used: Dictionary[int, bool] = {}
	for other: Mark in _known.values():
		if other.kind_key == mark.kind_key:
			used[other.number] = true
	mark.number = 1
	while used.has(mark.number):
		mark.number += 1
	_known[target] = mark
	return mark


## Half side of the frame of a target, which is `target.radius` metres in size.
func _half_of(target: CombatTarget, place: Vector3, at: Vector2) -> float:
	var rim: Vector2 = camera.unproject_position(place + camera.global_basis.x * target.radius)
	return clampf(snappedf(rim.distance_to(at) * HALF_SHARE, HALF_STEP), HALF_MIN, HALF_MAX)


## Aimed at: thin square with strong corners on a dark rim. Else thin corners only.
func _frame_shape(half: float, color: Color, is_aimed: bool) -> TriangleBatch:
	var key: Vector3i = Vector3i(roundi(half), color.to_rgba32(), int(is_aimed))
	var shape: TriangleBatch = _frames.get(key, null)
	if shape != null:
		return shape
	shape = TriangleBatch.new()
	var arm: float = maxf(half * (0.45 if is_aimed else 0.3), 7.0 if is_aimed else 5.0)
	var styles: Array[Array] = [[3.5, Color(UiTheme.INK, 0.35)], [1.75, Color(color, BACKGROUND)]]
	if is_aimed:
		styles = [[7.5, Color(UiTheme.INK, 0.6)], [4.5, color]]
		shape.add_rect_outline(Rect2(-Vector2.ONE * half, Vector2.ONE * half * 2.0), 1.5, Color(color, 0.85))
	for style: Array in styles:
		var width: float = style[0]
		var paint: Color = style[1]
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var c: Vector2 = corner * half
			# The arms overlap by half a line, which closes the corner.
			var reach: Vector2 = corner * width * 0.5
			shape.add_polyline([c - Vector2(corner.x * arm, 0.0), c + Vector2(reach.x, 0.0)], width, paint)
			shape.add_polyline([c + Vector2(0.0, reach.y), c - Vector2(0.0, corner.y * arm)], width, paint)
	_frames[key] = shape
	return shape


func _add_bar(batch: TriangleBatch, mark: Mark) -> void:
	mark.bar = Rect2()
	var ratio: float = mark.ratio()
	if ratio >= 1.0:
		return
	var width: float = maxf(mark.frame.size.x, BAR_NARROWEST)
	var top_left: Vector2 = Vector2(mark.frame.get_center().x - width * 0.5, mark.frame.position.y - GAP - BAR_HEIGHT)
	mark.bar = Rect2(top_left, Vector2(width, BAR_HEIGHT))
	batch.add_rect(mark.bar.grow(1.5), Color(UiTheme.INK, 0.85))
	batch.add_rect(Rect2(top_left, Vector2(maxf(width * ratio, 2.0), BAR_HEIGHT)), bar_color(ratio))


func _add_tag(
	batch: TriangleBatch,
	texts: Array[Array],
	lines: TextCache,
	mark: Mark,
	font_size: int,
	screen: Rect2,
	taken: Array[Rect2]
) -> void:
	# Two texts: the title never changes and the hundred percentages repeat, so nothing is shaped anew.
	var title: TextLine = lines.line(mark.title(), font_size)
	var percent: TextLine = lines.line(mark.percent(), font_size)
	var size: Vector2 = Vector2(title.get_size().x + percent.get_size().x, title.get_size().y) + TAG_PAD * 2.0
	var left: float = mark.frame.get_center().x - size.x * 0.5
	var above: float = (mark.bar.position.y if mark.bar.has_area() else mark.frame.position.y) - GAP - size.y
	mark.tag = Rect2()
	for top: float in [above, mark.frame.end.y + GAP]:
		var place: Rect2 = Rect2(Vector2(left, top).round(), size)
		if screen.encloses(place) and _is_free(place, taken):
			mark.tag = place
			break
	if not mark.tag.has_area():
		return
	taken.append(mark.tag)
	batch.add_rect(mark.tag, Color(mark.color, 0.95 if mark.is_aimed else BACKGROUND))
	var at: Vector2 = mark.tag.position + TAG_PAD
	texts.append([title, at, UiTheme.INK])
	texts.append([percent, at + Vector2(title.get_size().x, 0.0), UiTheme.INK])


static func _is_free(place: Rect2, taken: Array[Rect2]) -> bool:
	for other: Rect2 in taken:
		if other.intersects(place):
			return false
	return true
