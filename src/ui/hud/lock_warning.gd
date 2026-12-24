# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Lock-on / missile warning (M3-06, docs/06-controls-ux.md §2): red border pulse plus a warning
## triangle with text, so the cue is never colour-only (audio comes from ThreatAudio). Driven by
## `CombatTarget.threat_changed`; animates only while a threat is active.
class_name LockWarning
extends Control

const COLOR: Color = Color(1.0, 0.18, 0.12)
const PULSE_HZ: float = 2.0
const BORDER: float = 10.0
const FONT_SIZE: int = 32
const TRIANGLE: Vector2 = Vector2(28.0, 24.0)
const GAP: float = 8.0
## Free space between the text and the middle of the screen, where the gunsight is.
const CENTRE_GAP: float = 90.0

var locks: int = 0
var incoming: int = 0
## SAM locks among `locks` (read from the bound target on every change).
var sam_locks: int = 0

## Bottom edge (canvas y) of the texts at the top of the screen; the warning stays under it.
var below: float = 0.0

var _target: CombatTarget

var _phase: float = 0.0


func _ready() -> void:
	# The offsets too: with the anchors alone the size stays zero, and the text went to the corner.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)
	visible = false


func bind(target: CombatTarget) -> void:
	_target = target
	target.threat_changed.connect(set_threat)
	set_threat(target.locks, target.incoming_missiles)


func set_threat(p_locks: int, p_incoming: int) -> void:
	locks = p_locks
	incoming = p_incoming
	sam_locks = _target.sam_locks if _target != null else 0
	var active: bool = is_active()
	visible = active
	set_process(active)
	_phase = 0.0
	queue_redraw()


func is_active() -> bool:
	return locks > 0 or incoming > 0


## "MISSILE" outranks "SAM LOCK", which outranks "LOCK".
func label_text() -> String:
	if incoming > 0:
		return "MISSILE"
	if sam_locks > 0:
		return "SAM LOCK"
	return "LOCK" if locks > 0 else ""


## Sets `below` under the lowest of `texts` that lies in the upper part of the screen.
func keep_below(texts: Array[Rect2]) -> void:
	below = 0.0
	for text: Rect2 in texts:
		if text.position.y < size.y * 0.4:
			below = maxf(below, text.end.y)


## Rectangle of the triangle and the text: at the top, left of the gunsight. Empty without a threat.
func label_rect() -> Rect2:
	if not is_active():
		return Rect2()
	var text: Vector2 = get_theme_default_font().get_string_size(label_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE)
	var box: Vector2 = Vector2(TRIANGLE.x + GAP + text.x, maxf(TRIANGLE.y, text.y))
	return Rect2(Vector2(size.x * 0.5 - CENTRE_GAP - box.x, maxf(size.y * 0.22 - box.y * 0.5, below + GAP)), box)


func _process(delta: float) -> void:
	_phase = fmod(_phase + delta * PULSE_HZ, 1.0)
	queue_redraw()


func _draw() -> void:
	if not is_active():
		return
	var alpha: float = 0.35 + 0.45 * (0.5 + 0.5 * cos(_phase * TAU))
	var color: Color = Color(COLOR, alpha)
	var r: Rect2 = Rect2(Vector2.ZERO, size)
	draw_rect(Rect2(r.position, Vector2(r.size.x, BORDER)), color)
	draw_rect(Rect2(Vector2(0, r.size.y - BORDER), Vector2(r.size.x, BORDER)), color)
	draw_rect(Rect2(r.position, Vector2(BORDER, r.size.y)), color)
	draw_rect(Rect2(Vector2(r.size.x - BORDER, 0), Vector2(BORDER, r.size.y)), color)
	var box: Rect2 = label_rect()
	var middle: float = box.get_center().y
	var tri: PackedVector2Array = [
		Vector2(box.position.x, middle + TRIANGLE.y * 0.5),
		Vector2(box.position.x + TRIANGLE.x * 0.5, middle - TRIANGLE.y * 0.5),
		Vector2(box.position.x + TRIANGLE.x, middle + TRIANGLE.y * 0.5),
	]
	draw_colored_polygon(tri, COLOR)
	var font: Font = get_theme_default_font()
	var baseline: Vector2 = Vector2(box.position.x + TRIANGLE.x + GAP, box.position.y + font.get_ascent(FONT_SIZE))
	draw_string(font, baseline, label_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, COLOR)
