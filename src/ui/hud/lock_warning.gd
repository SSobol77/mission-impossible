# SPDX-License-Identifier: GPL-2.0-only
## Lock-on / missile warning (M3-06, docs/06-controls-ux.md §2): red border pulse plus a warning
## triangle with text, so the cue is never colour-only (audio comes from ThreatAudio). Driven by
## `CombatTarget.threat_changed`; animates only while a threat is active.
class_name LockWarning
extends Control

const COLOR: Color = Color(1.0, 0.18, 0.12)
const PULSE_HZ: float = 2.0
const BORDER: float = 10.0

var locks: int = 0
var incoming: int = 0
## SAM locks among `locks` (read from the bound target on every change).
var sam_locks: int = 0

var _target: CombatTarget

var _phase: float = 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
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
	var centre: Vector2 = Vector2(size.x * 0.5, size.y * 0.22)
	var tri: PackedVector2Array = [centre + Vector2(-70, 12), centre + Vector2(-56, -12), centre + Vector2(-42, 12)]
	draw_colored_polygon(tri, COLOR)
	draw_string(
		get_theme_default_font(), centre + Vector2(-34, 12), label_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, 32, COLOR
	)
