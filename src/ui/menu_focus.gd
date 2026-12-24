# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Where an arrow key, the D-pad or the stick moves the focus in a menu (M8-23, docs/06-controls-ux.md §3).
##
## Rules: the nearest item in that direction; at the edge around to the far end of the same row or column; an item
## without neighbours on an axis goes to the previous or next item, so every arrow does something on every item. Only
## items that the mouse could press as well take part, so an open window keeps the focus from the screen under it.
## Items of a scroll area that are scrolled out of sight are reached from inside that area.
## Pure: reads the controls and never changes them.
class_name MenuFocus
extends RefCounted

## Weight of the distance across the direction, for items that are not in the same row or column, and of the
## distance between the middles of those that are.
const ACROSS: float = 2.5
const MIDDLE: float = 0.15


## A control as the mouse sees it: the visible part of its rectangle and its place in the drawing order.
class Item:
	extends RefCounted
	var control: Control
	var rect: Rect2
	var layer: int
	var order: int
	var scroll: ScrollContainer


## Items under `root` that can take the focus now, in the order of the tree.
static func items(root: Node) -> Array[Item]:
	var seen: Array[Item] = []
	_collect(root, 0, null, seen)
	var out: Array[Item] = []
	for item: Item in seen:
		if _takes_focus(item.control) and not _is_covered(item, seen):
			out.append(item)
	return out


static func find(control: Control, among: Array[Item]) -> Item:
	for item: Item in among:
		if item.control == control:
			return item
	return null


## The item that `direction` (Vector2.LEFT ...) leads to from `from`; null when there is no other item.
static func next(from: Item, direction: Vector2, among: Array[Item]) -> Item:
	var others: Array[Item] = among.filter(func(item: Item) -> bool: return item.control != from.control)
	if others.is_empty():
		return null
	var open_areas: Array[ScrollContainer] = []
	for item: Item in others:
		if item.scroll != null and _is_in_sight(item):
			open_areas.append(item.scroll)
	var inside: Array[Item] = []
	var outside: Array[Item] = []
	for item: Item in others:
		if item.scroll != null and item.scroll == from.scroll:
			inside.append(item)
		elif item.scroll == null or not open_areas.has(item.scroll) or _is_in_sight(item):
			# An area with all its items scrolled away is entered at its edge.
			outside.append(_shown(item))
	var both: Array[Item] = inside + outside
	var shown: Item = _shown(from)
	var is_vertical: bool = direction.y != 0.0
	var found: Item = null
	if is_vertical:
		found = _nearest(from, direction, inside)
	if found == null:
		found = _nearest(shown, direction, outside if is_vertical else both)
	if found == null:
		found = _farthest(shown, -direction, both)
	if found == null:
		var step: int = 1 if direction.x + direction.y > 0.0 else -1
		var at: int = among.find(from)
		found = among[posmod(at + step, among.size())]
	return find(found.control, among)


static func _collect(node: Node, layer: int, scroll: ScrollContainer, out: Array[Item]) -> void:
	if node is Window and not node.is_inside_tree():
		return
	if node is CanvasItem and not (node as CanvasItem).visible:
		return
	if node is CanvasLayer:
		if not (node as CanvasLayer).visible:
			return
		layer = (node as CanvasLayer).layer
	if node is Control:
		var control: Control = node as Control
		if control.size.x > 0.0 and control.size.y > 0.0:
			var item: Item = Item.new()
			item.control = control
			item.rect = LayoutAudit.canvas_rect(control)
			item.layer = layer
			item.order = out.size()
			item.scroll = scroll
			out.append(item)
	if node is ScrollContainer:
		scroll = node as ScrollContainer
	# The tab bar of a TabContainer is an internal child.
	for child: Node in node.get_children(true):
		if not child is Window and not child is SubViewport:
			_collect(child, layer, scroll, out)


static func _takes_focus(control: Control) -> bool:
	if control.focus_mode != Control.FOCUS_ALL:
		return false
	return not (control is BaseButton and (control as BaseButton).disabled)


static func _is_in_sight(item: Item) -> bool:
	return LayoutAudit.scroll_clipped(item.control, item.rect).has_area()


## `item` where it will be once its scroll area has brought it into sight.
static func _shown(item: Item) -> Item:
	if item.scroll == null or _is_in_sight(item):
		return item
	var out: Item = Item.new()
	out.control = item.control
	var area: Rect2 = LayoutAudit.canvas_rect(item.scroll)
	out.rect = item.rect
	out.rect.position.y = clampf(
		item.rect.position.y, area.position.y, maxf(area.end.y - item.rect.size.y, area.position.y)
	)
	return out


## Whether something drawn later takes the mouse at the middle of `item` (scrolled out: of its scroll area).
static func _is_covered(item: Item, seen: Array[Item]) -> bool:
	var area: Rect2 = LayoutAudit.scroll_clipped(item.control, item.rect)
	var scrolled_out: bool = not area.has_area()
	if scrolled_out:
		area = LayoutAudit.canvas_rect(item.scroll)
	var point: Vector2 = area.get_center()
	for other: Item in seen:
		if other.control.mouse_filter == Control.MOUSE_FILTER_IGNORE or not other.rect.has_point(point):
			continue
		if other.layer < item.layer or (other.layer == item.layer and other.order <= item.order):
			continue
		if item.control.is_ancestor_of(other.control):
			continue
		if scrolled_out and item.scroll.is_ancestor_of(other.control):
			continue
		if LayoutAudit.scroll_clipped(other.control, other.rect).has_point(point):
			return true
	return false


## Start and end of `rect` along the axis of `direction`, growing with it.
static func _along(rect: Rect2, direction: Vector2) -> Vector2:
	var a: float = rect.position.dot(direction)
	var b: float = rect.end.dot(direction)
	return Vector2(minf(a, b), maxf(a, b))


## Distance of the two rectangles across `direction`; 0 or less when they share a row or column.
static func _across(a: Rect2, b: Rect2, direction: Vector2) -> float:
	var side: Vector2 = direction.orthogonal().abs()
	var one: Vector2 = _along(a, side)
	var two: Vector2 = _along(b, side)
	return maxf(one.x, two.x) - minf(one.y, two.y)


static func _nearest(from: Item, direction: Vector2, among: Array[Item]) -> Item:
	var best: Item = null
	var best_score: float = INF
	var start: Vector2 = _along(from.rect, direction)
	for item: Item in among:
		var span: Vector2 = _along(item.rect, direction)
		var gap: float = span.x - start.y
		var ahead: float = (item.rect.get_center() - from.rect.get_center()).dot(direction)
		if ahead <= 0.0 or gap < -0.5 * minf(span.y - span.x, start.y - start.x):
			continue
		var across: float = maxf(_across(from.rect, item.rect, direction), 0.0)
		# Left and right stay in the row; up and down reach everything above or below.
		if direction.x != 0.0 and across > ahead:
			continue
		var aside: Vector2 = (item.rect.get_center() - from.rect.get_center()) * direction.orthogonal().abs()
		var score: float = maxf(gap, 0.0) + across * ACROSS + aside.length() * MIDDLE
		if score < best_score:
			best_score = score
			best = item
	return best


## The last item of the same row or column on the way in `direction`.
static func _farthest(from: Item, direction: Vector2, among: Array[Item]) -> Item:
	var best: Item = null
	var best_distance: float = 0.0
	for item: Item in among:
		if _across(from.rect, item.rect, direction) >= 0.0:
			continue
		var ahead: float = (item.rect.get_center() - from.rect.get_center()).dot(direction)
		if ahead > best_distance and _along(item.rect, direction).x >= _along(from.rect, direction).x:
			best_distance = ahead
			best = item
	return best
