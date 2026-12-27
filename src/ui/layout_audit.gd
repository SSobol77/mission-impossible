# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Automatic layout checks for one screen at one viewport size (M6-08, docs/assets/14-ui.md §6).
##
## Walks the visible Controls under a root and reports, as text lines:
## - L1 `offscreen`: a control leaves the viewport (controls inside a ScrollContainer are checked
##   through the container, since they may scroll; pictures without input inside a control with
##   `clip_contents` are cropped on purpose and checked through that control);
## - L2 `unsafe`: an interactive control leaves the safe area (display cutout, rounded corners);
## - L3 `small`: an interactive control is smaller than the 48 dp touch target on either axis;
## - L4 `overlap`: two interactive controls overlap;
## - L5 `broken word`: a label or button is too narrow for a word, whose last letters stand in the next line.
## Interactive means BaseButton, Range (not ProgressBar), LineEdit or ItemList that receives
## mouse/touch input.
## Rects are in viewport units (canvas transform applied), so CanvasLayer HUDs are measured too.
## `px_per_dp` converts dp to viewport units for the screen being emulated. Pure: never mutates.
class_name LayoutAudit
extends RefCounted

const MIN_TARGET_DP: float = 48.0
## Rounding tolerance in viewport units.
const TOLERANCE: float = 1.0
## Code points from here on (CJK and its punctuation) break between any two characters.
const FIRST_CJK: int = 0x2E80


class Report:
	extends RefCounted
	var issues: PackedStringArray = PackedStringArray()
	var controls: int = 0
	var interactive: int = 0
	## Smallest interactive control dimension, in dp (INF when there is none).
	var min_target_dp: float = INF

	func passed() -> bool:
		return issues.is_empty()


## Audits every visible Control under `root`.
static func audit(root: Node, viewport_rect: Rect2, safe_rect: Rect2, px_per_dp: float) -> Report:
	var report: Report = Report.new()
	var targets: Array[Control] = []
	var rects: Array[Rect2] = []
	var min_units: float = MIN_TARGET_DP * px_per_dp - TOLERANCE
	for control: Control in visible_controls(root):
		report.controls += 1
		var rect: Rect2 = canvas_rect(control)
		var bounded: bool = in_scroll_container(control) or is_cropped_picture(control)
		if not bounded and not contains(viewport_rect, rect):
			report.issues.append("offscreen %s %s" % [describe(control), _fmt(rect)])
		var word: String = broken_word(control)
		if word != "":
			report.issues.append("broken word '%s' in %s" % [word, describe(control)])
		if not is_interactive(control):
			continue
		report.interactive += 1
		report.min_target_dp = minf(report.min_target_dp, minf(rect.size.x, rect.size.y) / px_per_dp)
		if not in_scroll_container(control) and not contains(safe_rect, rect):
			report.issues.append("unsafe %s %s" % [describe(control), _fmt(rect)])
		if rect.size.x < min_units or rect.size.y < min_units:
			var dp: Vector2 = rect.size / px_per_dp
			report.issues.append("small %s %.0fx%.0f dp" % [describe(control), dp.x, dp.y])
		# Only the part shown by a scroll area can overlap something: the rest is not drawn or touchable.
		rect = scroll_clipped(control, rect)
		if not rect.has_area():
			continue
		for i: int in targets.size():
			if overlaps(rects[i], rect):
				report.issues.append("overlap %s %s" % [describe(targets[i]), describe(control)])
		targets.append(control)
		rects.append(rect)
	return report


## Part of `rect` left visible by the scroll containers around `control`.
static func scroll_clipped(control: Control, rect: Rect2) -> Rect2:
	var node: Node = control.get_parent()
	while node != null:
		if node is ScrollContainer:
			rect = rect.intersection(canvas_rect(node as Control))
		node = node.get_parent()
	return rect


## Controls under `root` (root included) that are visible in the tree and have an area.
static func visible_controls(root: Node) -> Array[Control]:
	var out: Array[Control] = []
	_collect(root, out)
	return out


static func _collect(node: Node, out: Array[Control]) -> void:
	if node is CanvasItem and not (node as CanvasItem).visible:
		return
	if node is CanvasLayer and not (node as CanvasLayer).visible:
		return
	if node is Control:
		var control: Control = node as Control
		if control.size.x > 0.0 and control.size.y > 0.0 and control.modulate.a > 0.0:
			out.append(control)
	for child: Node in node.get_children():
		_collect(child, out)


static func is_interactive(control: Control) -> bool:
	if control.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		return false
	if control is ProgressBar:
		return false
	return control is BaseButton or control is Range or control is LineEdit or control is ItemList


static func in_scroll_container(control: Control) -> bool:
	var node: Node = control.get_parent()
	while node != null:
		if node is ScrollContainer:
			return true
		node = node.get_parent()
	return false


## Picture or 3D view without buttons whose parent cuts it off at its own edge, such as a backdrop.
static func is_cropped_picture(control: Control) -> bool:
	var parent: Control = control.get_parent_control()
	return parent != null and parent.clip_contents and (control is TextureRect or control is SubViewportContainer)


static func canvas_rect(control: Control) -> Rect2:
	return control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)


static func contains(outer: Rect2, inner: Rect2) -> bool:
	return outer.grow(TOLERANCE).encloses(inner)


static func overlaps(a: Rect2, b: Rect2) -> bool:
	var common: Rect2 = a.intersection(b)
	return common.size.x > TOLERANCE and common.size.y > TOLERANCE


## First word that does not fit in one line of a wrapping Label or Button; empty when every word does.
## Languages written without spaces break anywhere, so only words of Latin and Cyrillic letters count.
static func broken_word(control: Control) -> String:
	var label: Label = control as Label
	var button: Button = control as Button
	var text: String = ""
	var width: float = control.size.x
	if label != null and label.autowrap_mode != TextServer.AUTOWRAP_OFF:
		text = label.atr(label.text)
		width -= label.get_theme_stylebox(&"normal").get_minimum_size().x
	elif button != null and button.autowrap_mode != TextServer.AUTOWRAP_OFF:
		text = button.atr(button.text)
		width -= button.get_theme_stylebox(&"normal").get_minimum_size().x
		if button.icon != null and button.icon_alignment != HORIZONTAL_ALIGNMENT_CENTER and not button.expand_icon:
			var icon_width: float = button.icon.get_width()
			var limit: int = button.get_theme_constant(&"icon_max_width")
			if limit > 0:
				icon_width = minf(icon_width, limit)
			width -= icon_width + button.get_theme_constant(&"h_separation")
	if text == "":
		return ""
	var font: Font = control.get_theme_font(&"font")
	var font_size: int = control.get_theme_font_size(&"font_size")
	for word: String in text.replace("\n", " ").replace("-", "- ").split(" ", false):
		if word.unicode_at(word.length() - 1) >= FIRST_CJK:
			continue
		if font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x > width + TOLERANCE:
			return word
	return ""


static func describe(control: Control) -> String:
	var text: String = ""
	if control is Button:
		text = (control as Button).text
	var label: String = String(control.name)
	if text != "":
		label += " '%s'" % text
	return label


static func _fmt(rect: Rect2) -> String:
	return "[%.0f,%.0f %.0fx%.0f]" % [rect.position.x, rect.position.y, rect.size.x, rect.size.y]
