# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Display safe area (notch, punch-hole, rounded corners) in viewport units, for every screen (M6-08).
##
## One source for the main menu, campaign map, briefing, hangar, mission HUD and touch controls.
## The display reports the safe area for the whole screen, so it only applies on mobile or in a
## fullscreen window; a desktop window uses the full viewport. `simulated_insets_px` (window pixels:
## left, top, right, bottom) replaces the display value; tools and tests use it to emulate a
## cutout (docs/09 §6, AVD `sc_notch_phone`); `notifier().insets_changed` fires when it changes.
class_name SafeArea
extends RefCounted

## Window-pixel insets that replace the display safe area while not ZERO (tools, tests).
static var simulated_insets_px: Vector4 = Vector4.ZERO

## Window-pixel cutouts that belong to `simulated_insets_px` (tools, tests).
static var simulated_cutouts_px: Array[Rect2] = []

static var _notifier: SafeAreaNotifier


## Notifies screens when the simulated insets change.
class SafeAreaNotifier:
	extends RefCounted
	signal insets_changed


## Sets (or clears with Vector4.ZERO) the simulated cutout and notifies the screens.
static func simulate(insets_px: Vector4, cutouts_px: Array[Rect2] = []) -> void:
	simulated_insets_px = insets_px
	simulated_cutouts_px = cutouts_px
	notifier().insets_changed.emit()


static func notifier() -> SafeAreaNotifier:
	if _notifier == null:
		_notifier = SafeAreaNotifier.new()
	return _notifier


## Insets (left, top, right, bottom) of the safe area in window pixels; ZERO when not applicable.
static func insets_px(window_size: Vector2i) -> Vector4:
	if simulated_insets_px != Vector4.ZERO:
		return simulated_insets_px
	if not applies():
		return Vector4.ZERO
	var window_rect: Rect2i = Rect2i(DisplayServer.window_get_position(), window_size)
	var safe: Rect2i = DisplayServer.get_display_safe_area().intersection(window_rect)
	if safe.size.x <= 0 or safe.size.y <= 0:
		return Vector4.ZERO
	return insets_of(Rect2i(Vector2i.ZERO, window_size), Rect2i(safe.position - window_rect.position, safe.size))


## True when the display safe area concerns this window: mobile, or a fullscreen desktop window.
static func applies() -> bool:
	if OS.has_feature("mobile"):
		return true
	var mode: DisplayServer.WindowMode = DisplayServer.window_get_mode()
	return mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


## Insets of `safe` inside `full` (both in the same units), never negative.
static func insets_of(full: Rect2i, safe: Rect2i) -> Vector4:
	return Vector4(
		maxi(safe.position.x - full.position.x, 0),
		maxi(safe.position.y - full.position.y, 0),
		maxi(full.end.x - safe.end.x, 0),
		maxi(full.end.y - safe.end.y, 0)
	)


## Window-pixel insets scaled to viewport units.
static func to_viewport(insets: Vector4, window_size: Vector2, viewport_size: Vector2) -> Vector4:
	if window_size.x <= 0.0 or window_size.y <= 0.0:
		return Vector4.ZERO
	var scale: Vector2 = viewport_size / window_size
	return Vector4(insets.x * scale.x, insets.y * scale.y, insets.z * scale.x, insets.w * scale.y)


## Safe-area insets of `viewport` in viewport units.
static func insets(viewport: Viewport) -> Vector4:
	var window_size: Vector2i = DisplayServer.window_get_size()
	return to_viewport(insets_px(window_size), Vector2(window_size), viewport.get_visible_rect().size)


## Safe rect of a viewport of `viewport_size` shown in a window of `window_size` pixels.
static func rect_in(viewport_size: Vector2, window_size: Vector2) -> Rect2:
	var m: Vector4 = to_viewport(insets_px(Vector2i(window_size)), window_size, viewport_size)
	var full: Rect2 = Rect2(Vector2.ZERO, viewport_size)
	var safe: Rect2 = Rect2(Vector2(m.x, m.y), viewport_size - Vector2(m.x + m.z, m.y + m.w))
	return safe if safe.has_area() else full


## Camera holes and notches in units of a viewport of `viewport_size` shown in a window of `window_size` pixels. Empty
## where the display names none (iOS does not), so a caller cannot tell where the strip beside them is free.
static func cutouts_in(viewport_size: Vector2, window_size: Vector2) -> Array[Rect2]:
	var out: Array[Rect2] = []
	if window_size.x <= 0.0 or window_size.y <= 0.0:
		return out
	var found: Array[Rect2] = simulated_cutouts_px
	var origin: Vector2 = Vector2.ZERO
	if simulated_insets_px == Vector4.ZERO:
		if not applies():
			return out
		found = DisplayServer.get_display_cutouts()
		origin = Vector2(DisplayServer.window_get_position())
	var scale: Vector2 = viewport_size / window_size
	for cutout: Rect2 in found:
		out.append(Rect2((cutout.position - origin) * scale, cutout.size * scale))
	return out
