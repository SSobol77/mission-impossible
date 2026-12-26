# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Flight controls on the screen (UI-HUD-TOUCH, M8-19): flight stick around the radar, FIRE, 2ND, SPECIAL, camera
## view (M8-22), throttle lever, pause. Look and places follow the owner's picture; `ControlMotion` animates them.
##
## Touch screens: receives screen-touch events, feeds them into a TouchState (read by
## TouchInputSource each physics tick) and draws the controls. Layout comes from TouchLayout with
## the safe area, screen density and the user's size / opacity / handedness settings; it is rebuilt
## on resize and settings change. On desktop the controls can be tried with the mouse
## (`emulate_with_mouse`, one finger) — start the game with `-- --touch` to enable them.
## Gamepad on mobile (M6-09): while a gamepad is the active input device (`InputDevice`) the controls
## are hidden and release every finger; the next touch shows them again. The radar stays in the HUD.
##
## Computers: with a `pilot` the same controls are instruments. They show what keyboard, mouse or gamepad
## ask of the aircraft, each with its key (`ControlKeys`), and take no input except a click on pause.
class_name TouchControls
extends Control

signal pause_requested
signal view_requested
signal layout_changed

## i18n keys of the worded buttons; the others have only their pictogram.
const LABELS: Dictionary[TouchLayout.TouchButton, String] = {
	TouchLayout.TouchButton.FIRE: "TOUCH_FIRE",
	TouchLayout.TouchButton.SECONDARY: "TOUCH_SECONDARY",
	TouchLayout.TouchButton.SPECIAL: "TOUCH_SPECIAL",
	TouchLayout.TouchButton.PAUSE: "",
	TouchLayout.TouchButton.VIEW: "TOUCH_VIEW",
}
## Pictogram of each button and its look on the round metal plate: width and middle of the pictogram,
## middle and size of the word, all as shares of the button radius.
const ICONS: Dictionary[TouchLayout.TouchButton, Array] = {
	TouchLayout.TouchButton.FIRE: ["icon_bullet", 0.966, -0.126, 0.53, 0.235],
	TouchLayout.TouchButton.SECONDARY: ["icon_rocket", 0.82, -0.17, 0.46, 0.28],
	TouchLayout.TouchButton.SPECIAL: ["icon_camera", 0.8, -0.2, 0.44, 0.34],
	TouchLayout.TouchButton.PAUSE: ["icon_pause", 0.53, 0.0, 0.0, 0.0],
	TouchLayout.TouchButton.VIEW: ["icon_view", 0.86, -0.2, 0.42, 0.36],
}
## What SPECIAL does in the aircraft flown: ability -> pictogram and word.
const SPECIALS: Dictionary[StringName, Array] = {
	Aircraft.RECON_CAMERA_ABILITY: ["icon_camera", "TOUCH_PHOTO"],
	Aircraft.FLARES_ABILITY: ["icon_flares", "TOUCH_FLARES"],
}
## What 2ND does in the aircraft flown (M8-38): pictogram and word.
const BOMBS: Array[String] = ["icon_bomb", "TOUCH_BOMBS"]
const MISSILES: Array[String] = ["icon_rocket", "TOUCH_MISSILES"]
const DECOYS: Array[String] = ["icon_flares", "TOUCH_DECOY"]
## Opacity of SPECIAL and 2ND when nothing is left.
const SPENT: float = 0.4
const PLATES: Dictionary[TouchLayout.TouchButton, String] = {
	TouchLayout.TouchButton.FIRE: "touch_fire",
	TouchLayout.TouchButton.SECONDARY: "touch_button",
	TouchLayout.TouchButton.SPECIAL: "touch_button",
	TouchLayout.TouchButton.PAUSE: "touch_pause",
	TouchLayout.TouchButton.VIEW: "touch_button",
}
const PICTURES: Array[String] = [
	"touch_fire",
	"touch_button",
	"touch_pause",
	"touch_knob",
	"touch_lever",
	"touch_lever_bracket",
	"touch_fire_ring",
	"stick_base",
	"stick_knob",
	"stick_arrow",
	"stick_wave",
	"stick_beam",
	"icon_plus",
	"icon_minus",
	"icon_flares",
	"icon_bomb",
]
## Lever picture in picture pixels: body inside the picture, its end caps, knob radius, bracket anchor.
const LEVER_BODY: Rect2 = Rect2(8, 8, 230, 607)
const LEVER_CAP: float = 200.0
const KNOB_RADIUS: float = 98.0
const LEVER_ICON: float = 0.35
const BRACKET_EDGE: float = 47.0
## Stick pictures: half sides that stand for the radar radius and for the knob's ring, sizes and places as
## shares of the radar radius.
const BASE_HALF: float = 360.0 / 346.7
const KNOB_SHARE: float = 0.262
const KNOB_HALF: float = 122.0 / 90.0
const PICTURE_UNIT: float = 1.0 / 346.7
const ARROW_PLACE: float = 0.43
const WAVE_PLACE: float = 0.64
const WAVE_SPREAD: float = 0.2
const WAVES: int = 3
const HINT_PERIOD_S: float = 1.4
## Deflection from which the arrow in front of the knob shows.
const ARROW_FROM: float = 0.2
const PRESS_DEPTH: float = 0.06
const RIPPLE_REACH: float = 0.22
const PRESSED_TINT: Color = Color(1.35, 1.45, 1.5, 1.0)
const LEVER_LABEL: String = "TOUCH_THROTTLE"
## Desktop preview: lay out as on a phone whose landscape height is this many dp (typical phones
## are 360-412 dp tall in landscape); real desktop DPI would make the controls tiny.
const PREVIEW_HEIGHT_DP: float = 380.0
## Instruments of a computer screen: as on a tablet this many dp high.
const PANEL_HEIGHT_DP: float = 640.0
## Text size on the lever's knob and largest width of a word as shares of the radius (a long word gets smaller).
const KNOB_TEXT: float = 0.45
const WORD_WIDTH: float = 1.12

## Lets the mouse act as one finger (desktop testing). Restored when the controls leave the tree.
@export var emulate_with_mouse: bool = false

var state: TouchState
var layout: TouchLayout
var opacity: float = 1.0
## Aircraft whose control inputs are shown (computers); null = touch controls.
var pilot: Aircraft:
	set(value):
		pilot = value
		aircraft = value
## Aircraft flown with these controls: SPECIAL and 2ND show what they do there.
var aircraft: Aircraft
var motion: ControlMotion = ControlMotion.new()
## What the tutorial asks for now, shown on the controls.
var hint: ControlHint = ControlHint.new()

## A bomb dropped now would hit: 2ND lights up.
var bombs_wanted: bool = false

var _previous_emulation: bool = false
## Ability on the SPECIAL button and whether it can be used, as last drawn.
var _special: StringName = &""
var _special_ready: bool = true
## The same for 2ND; -1 = the aircraft has no second weapon.
var _secondary: Array[String] = []
var _secondary_left: int = 0
## Pictures by name; a texture that only `_draw` knows would be freed before the frame is drawn.
var _pictures: Dictionary[String, Texture2D] = {}


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for art: String in PICTURES:
		_pictures[art] = UiFlightTheme.picture(art)
	for look: Array in ICONS.values():
		var icon: String = look[0]
		_pictures[icon] = UiFlightTheme.picture(icon)
	state = TouchState.new(TouchLayout.new(Vector2(1920.0, 1080.0), Rect2(), 1.0))


func _ready() -> void:
	update_visibility_for(InputDevice.active)
	rebuild_layout()
	get_viewport().size_changed.connect(rebuild_layout)
	SafeArea.notifier().insets_changed.connect(rebuild_layout)
	Settings.settings_changed.connect(_on_settings_changed)
	state.button_pressed.connect(_on_button_pressed)
	_previous_emulation = Input.emulate_touch_from_mouse
	if emulate_with_mouse:
		Input.emulate_touch_from_mouse = true


func _exit_tree() -> void:
	if emulate_with_mouse:
		Input.emulate_touch_from_mouse = _previous_emulation


## True on touch devices, mobile exports, or when the user passed `--touch` after `--`.
static func touch_mode_requested() -> bool:
	return (
		DisplayServer.is_touchscreen_available()
		or OS.has_feature("mobile")
		or OS.get_cmdline_user_args().has("--touch")
	)


## Recomputes the layout for the current viewport, safe area, density and settings.
func rebuild_layout() -> void:
	var vp_size: Vector2 = get_viewport_rect().size
	var window_size: Vector2 = Vector2(DisplayServer.window_get_size())
	var density: float = TouchLayout.density(DisplayServer.screen_get_dpi(), window_size.y, vp_size.y)
	if pilot != null:
		density = vp_size.y / PANEL_HEIGHT_DP
	elif emulate_with_mouse:
		density = vp_size.y / PREVIEW_HEIGHT_DP
	var user_scale: float = Settings.get_value(&"controls", &"touch_scale")
	var mirror: bool = Settings.get_value(&"controls", &"left_handed")
	var user_opacity: float = Settings.get_value(&"controls", &"touch_opacity")
	opacity = clampf(user_opacity, 0.3, 1.0)
	var cutouts: Array[Rect2] = SafeArea.cutouts_in(vp_size, window_size)
	layout = TouchLayout.new(vp_size, safe_area_in_viewport(vp_size, window_size), density, user_scale, mirror, cutouts)
	state.set_layout(layout)
	queue_redraw()
	layout_changed.emit()


## Display safe area (notch, cut-outs, rounded corners) converted to viewport coordinates.
static func safe_area_in_viewport(vp_size: Vector2, window_size: Vector2) -> Rect2:
	return SafeArea.rect_in(vp_size, window_size)


func _input(event: InputEvent) -> void:
	var changed: bool = InputDevice.observe(event)
	if pilot != null:
		if changed:
			queue_redraw()
		_click_pause(event as InputEventMouseButton)
		return
	if update_visibility_for(InputDevice.active):
		return
	if state.handle_event(event):
		get_viewport().set_input_as_handled()
		queue_redraw()


## Hides the controls while `device` is a gamepad. Returns true when they are hidden (the event is
## then not a touch-control event). Hiding releases held fingers so no intent sticks.
func update_visibility_for(device: InputDevice.Kind) -> bool:
	var hide_controls: bool = device == InputDevice.Kind.GAMEPAD and pilot == null
	if hide_controls and visible:
		state.release_all()
	visible = not hide_controls
	return hide_controls


## The guns fire with the left mouse button, so only a click on the pause button is taken.
func _click_pause(event: InputEventMouseButton) -> void:
	if event == null or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if layout.button_at(event.position) == TouchLayout.TouchButton.PAUSE:
		get_viewport().set_input_as_handled()
		pause_requested.emit()


func _process(delta: float) -> void:
	var target: Vector2 = state.stick_vector
	var held: bool = state.is_stick_active()
	var throttle: float = state.throttle
	if pilot != null:
		var intent: ControlIntent = pilot.last_intent
		target = Vector2(intent.steer.x, intent.pitch).limit_length(1.0)
		held = target != Vector2.ZERO
		throttle = intent.steer.y
	var moved: bool = motion.advance(delta, target, held, throttle, pressed_buttons(), hint.is_active() or bombs_wanted)
	var changed: bool = _refresh_secondary()
	if _refresh_special() or changed or moved:
		queue_redraw()


## Follows the aircraft, which can be swapped in flight, and its flares. Returns true when the button changes.
func _refresh_special() -> bool:
	if not is_instance_valid(aircraft) or aircraft.definition == null:
		return false
	var ability: StringName = aircraft.definition.special_ability_id
	var can_use: bool = ability != Aircraft.FLARES_ABILITY or aircraft.flare_charges > 0
	if ability == _special and can_use == _special_ready:
		return false
	_special = ability
	_special_ready = can_use
	return true


## Second weapon of the aircraft and what is left of it. Returns true when the button changes.
func _refresh_secondary() -> bool:
	if not is_instance_valid(aircraft) or aircraft.definition == null:
		return false
	var kind: Array[String] = []
	var left: int = 0
	if aircraft.bomb_bay != null:
		kind = BOMBS
		left = aircraft.bomb_bay.ammo_left
	elif aircraft.missile_launcher != null:
		kind = MISSILES
		left = aircraft.missile_launcher.ammo_left
	elif aircraft.decoy_launcher != null:
		kind = DECOYS
		left = aircraft.decoy_launcher.charges_left
	if kind == _secondary and left == _secondary_left:
		return false
	_secondary = kind
	_secondary_left = left
	return true


## Text on `button`: what it does, and for the second weapon how many are left.
func caption(button: TouchLayout.TouchButton) -> String:
	var word: String = tr(label_key(button))
	if button == TouchLayout.TouchButton.SECONDARY and not _secondary.is_empty():
		return "%s %d" % [word, _secondary_left]
	return word


## Word on `button` (i18n key).
func label_key(button: TouchLayout.TouchButton) -> String:
	if button == TouchLayout.TouchButton.SPECIAL and SPECIALS.has(_special):
		return str(SPECIALS[_special][1])
	if button == TouchLayout.TouchButton.SECONDARY and not _secondary.is_empty():
		return _secondary[1]
	return LABELS[button]


func _icon_of(button: TouchLayout.TouchButton) -> Texture2D:
	if button == TouchLayout.TouchButton.SPECIAL and SPECIALS.has(_special):
		return _pictures[str(SPECIALS[_special][0])]
	if button == TouchLayout.TouchButton.SECONDARY and not _secondary.is_empty():
		return _pictures[_secondary[0]]
	var look: Array = ICONS[button]
	return _pictures[str(look[0])]


## Buttons held now, by a finger or, on a computer, by key, mouse or gamepad.
func pressed_buttons() -> Array[TouchLayout.TouchButton]:
	var out: Array[TouchLayout.TouchButton] = []
	for button: TouchLayout.TouchButton in TouchLayout.RADIUS_DP:
		if state.is_pressed(button):
			out.append(button)
	if pilot != null:
		if pilot.last_intent.fire_primary:
			out.append(TouchLayout.TouchButton.FIRE)
		if pilot.last_intent.fire_secondary:
			out.append(TouchLayout.TouchButton.SECONDARY)
		if pilot.last_intent.special:
			out.append(TouchLayout.TouchButton.SPECIAL)
	return out


## Shows what a tutorial step asks of a player in `band`; null = nothing.
func set_hint(step: TutorialStepDef, band: AltitudeBand.Band) -> void:
	if hint.set_step(step, band):
		queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		state.release_all()
		queue_redraw()


func _draw() -> void:
	if layout == null:
		return
	var font: Font = get_theme_font(&"font", UiFlightTheme.WORD)
	_draw_stick()
	_draw_lever(font)
	for button: TouchLayout.TouchButton in layout.centers:
		_draw_button(font, button)
	if pilot != null:
		ControlKeys.draw(self, font)


func _draw_button(font: Font, button: TouchLayout.TouchButton) -> void:
	var center: Vector2 = layout.centers[button]
	var press: float = motion.press_of(button)
	var wanted: bool = hint.button == button
	if button == TouchLayout.TouchButton.SECONDARY and bombs_wanted:
		wanted = true
	var asked: float = hint.pulse(motion.hint_time) if wanted else 0.0
	var radius: float = layout.radii[button] * (1.0 - PRESS_DEPTH * press)
	var tint: Color = _tint(maxf(press, asked * 0.7))
	var face: Color = tint
	var is_spent: bool = aircraft != null and _secondary_left <= 0
	if button == TouchLayout.TouchButton.SPECIAL:
		is_spent = not _special_ready
	if is_spent and button in [TouchLayout.TouchButton.SPECIAL, TouchLayout.TouchButton.SECONDARY]:
		face.a *= SPENT
	_draw_ripple(button, center, asked)
	draw_texture_rect(_pictures[PLATES[button]], _square(center, radius), false, tint)
	if button == TouchLayout.TouchButton.FIRE:
		# The dashes turn while the guns fire; the metal around them stays where it is.
		draw_set_transform(center, motion.ring_angle)
		draw_texture_rect(_pictures["touch_fire_ring"], _square(Vector2.ZERO, radius), false, tint)
		draw_set_transform(Vector2.ZERO)
	var look: Array = ICONS[button]
	var picture: Texture2D = _icon_of(button)
	var icon_width: float = look[1]
	var icon_y: float = look[2]
	var extent: Vector2 = picture.get_size() * (icon_width * radius / picture.get_width())
	draw_texture_rect(picture, Rect2(center + Vector2(0.0, icon_y * radius) - extent * 0.5, extent), false, face)
	if LABELS[button] != "":
		var text_y: float = look[3]
		var text_size: float = look[4]
		_draw_label(font, caption(button), center + Vector2(0.0, text_y * radius), radius, text_size, WORD_WIDTH)


## Ring of light that leaves a pressed button, or comes again and again from the one the tutorial asks for.
func _draw_ripple(button: TouchLayout.TouchButton, center: Vector2, asked: float) -> void:
	var progress: float = motion.ripple_of(button)
	if progress >= 1.0 and asked > 0.0:
		progress = 1.0 - asked
	if progress >= 1.0:
		return
	var radius: float = layout.radii[button] * (1.0 + RIPPLE_REACH * progress)
	var width: float = layout.radii[button] * 0.07 * (1.0 - progress * 0.5)
	draw_arc(center, radius, 0.0, TAU, 64, Color(UiFlightTheme.CYAN, (1.0 - progress) * opacity), width, true)


## Colour factor of the metal parts: the opacity of the settings, brighter the further a finger presses.
func _tint(press: float) -> Color:
	return Color(Color.WHITE.lerp(PRESSED_TINT, press), opacity)


static func _square(center: Vector2, radius: float) -> Rect2:
	return Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)


func _draw_label(font: Font, text: String, center: Vector2, radius: float, share: float, width_share: float) -> void:
	var font_size: int = label_font_size(font, text, radius, share, width_share)
	var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size).x
	var baseline: Vector2 = center + Vector2(-width * 0.5, font_size * 0.355)
	var color: Color = Color(UiFlightTheme.METAL, opacity)
	draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


## Throttle lever: a slot with + at the fast end, - at the slow end and the knob, which glides to its notch
## between two glowing brackets.
func _draw_lever(font: Font) -> void:
	var slot: Rect2 = layout.lever_rect
	var scaling: float = slot.size.x / LEVER_BODY.size.x
	var half: float = slot.size.x * 0.5
	var knob: Vector2 = slot.get_center() - Vector2(0.0, motion.lever * slot.size.y / 3.0)
	var held: float = 1.0 if state.lever_finger != TouchState.NO_FINGER else 0.0
	_draw_brackets(slot, knob.y, scaling, maxf(held, hint.pulse(motion.hint_time) if hint.lever != 0 else 0.0))
	_draw_lever_body(slot, scaling)
	for notch: int in [-1, 1]:
		var icon: Texture2D = _pictures["icon_plus" if notch > 0 else "icon_minus"]
		var extent: Vector2 = icon.get_size() * (LEVER_ICON * slot.size.x / icon.get_width())
		var shown: float = clampf(absf(motion.lever - notch), 0.0, 1.0) * opacity
		var asked: float = hint.pulse(motion.hint_time) if hint.lever == notch else 0.0
		var tint: Color = Color(Color.WHITE.lerp(PRESSED_TINT, asked), shown)
		draw_texture_rect(icon, Rect2(layout.lever_knob(notch) - extent * 0.5, extent), false, tint)
	var radius: float = half * KNOB_RADIUS * 2.0 / LEVER_BODY.size.x
	draw_texture_rect(_pictures["touch_knob"], _square(knob, radius), false, _tint(held))
	_draw_label(font, tr(LEVER_LABEL), knob, radius, KNOB_TEXT, WORD_WIDTH)


## The caps of the body keep their form; only the rails between them follow the length of the slot.
func _draw_lever_body(slot: Rect2, scaling: float) -> void:
	var picture: Texture2D = _pictures["touch_lever"]
	var extent: Vector2 = picture.get_size()
	var left: float = slot.position.x - LEVER_BODY.position.x * scaling
	var top: float = slot.position.y - LEVER_BODY.position.y * scaling
	var bottom: float = slot.end.y + (extent.y - LEVER_BODY.end.y) * scaling
	var cap: float = minf(LEVER_CAP * scaling, (bottom - top) * 0.5)
	var source: PackedFloat32Array = [0.0, LEVER_CAP, extent.y - LEVER_CAP, extent.y]
	var target: PackedFloat32Array = [top, top + cap, bottom - cap, bottom]
	for part: int in 3:
		var to: Rect2 = Rect2(left, target[part], extent.x * scaling, target[part + 1] - target[part])
		var from: Rect2 = Rect2(0.0, source[part], extent.x, source[part + 1] - source[part])
		if to.has_area():
			draw_texture_rect_region(picture, to, from, _tint(0.0))


func _draw_brackets(slot: Rect2, y: float, scaling: float, light: float) -> void:
	var picture: Texture2D = _pictures["touch_lever_bracket"]
	var extent: Vector2 = picture.get_size()
	for side: int in [-1, 1]:
		var edge: float = slot.position.x if side < 0 else slot.end.x
		draw_set_transform(Vector2(edge, y), 0.0, Vector2(-side, 1.0) * scaling)
		draw_texture_rect(picture, Rect2(Vector2(-BRACKET_EDGE, -extent.y * 0.5), extent), false, _tint(light))
	draw_set_transform(Vector2.ZERO)


## Text size of a word: `share` of the radius, smaller when it would be wider than `width_share` of it.
static func label_font_size(
	font: Font, text: String, radius: float, share: float = KNOB_TEXT, width_share: float = WORD_WIDTH
) -> int:
	var wanted: int = int(radius * share)
	var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, wanted).x
	return wanted if width <= radius * width_share else int(wanted * radius * width_share / width)


func _draw_stick() -> void:
	var origin: Vector2 = layout.stick_center
	var radius: float = layout.radar_radius
	var knob: Vector2 = origin + motion.knob * layout.stick_travel
	var light: float = lerpf(1.0, 1.25, motion.glow)
	var tint: Color = Color(light, light, light, opacity)
	draw_texture_rect(_pictures["stick_base"], _square(origin, radius * BASE_HALF), false, tint)
	if motion.knob.length() >= ARROW_FROM:
		_draw_deflection(origin, knob, radius)
	elif hint.stick != Vector2.ZERO:
		_draw_stick_hint(origin, radius)
	draw_texture_rect(_pictures["stick_knob"], _square(knob, radius * KNOB_SHARE * KNOB_HALF), false, tint)


## Moved stick: a trail of light from the middle to the knob and an arrow in front of it.
func _draw_deflection(origin: Vector2, knob: Vector2, radius: float) -> void:
	var angle: float = motion.knob.angle()
	var strength: float = clampf((motion.knob.length() - ARROW_FROM) / 0.4, 0.0, 1.0) * opacity
	var trail: Vector2 = Vector2(knob.distance_to(origin), radius * KNOB_SHARE * 2.0)
	# The beam fades away from the knob, back to the middle.
	draw_set_transform(knob, angle + PI)
	var beam: Rect2 = Rect2(Vector2(0.0, -trail.y * 0.5), trail)
	draw_texture_rect(_pictures["stick_beam"], beam, false, Color(1.0, 1.0, 1.0, strength))
	draw_set_transform(Vector2.ZERO)
	_draw_turned("stick_arrow", knob + motion.knob.normalized() * radius * 0.37, angle, radius, strength)


## Tutorial: the arrow slides out of the knob and waves run ahead of it, as in the owner's picture.
func _draw_stick_hint(origin: Vector2, radius: float) -> void:
	var angle: float = hint.stick.angle()
	var phase: float = fmod(motion.hint_time / HINT_PERIOD_S, 1.0)
	if hint.is_calm():
		phase = 0.5
	var height: float = radius * KNOB_SHARE * 2.0
	draw_set_transform(origin, angle)
	var beam: Rect2 = Rect2(0.0, -height * 0.5, radius * 0.65, height)
	draw_texture_rect(_pictures["stick_beam"], beam, false, Color(1.0, 1.0, 1.0, opacity))
	draw_set_transform(Vector2.ZERO)
	var slide: float = 0.05 * sin(phase * TAU)
	_draw_turned("stick_arrow", origin + hint.stick * radius * (ARROW_PLACE + slide), angle, radius, opacity)
	for i: int in WAVES:
		var place: float = fmod(phase + float(i) / WAVES, 1.0)
		var at: Vector2 = origin + hint.stick * radius * (WAVE_PLACE + WAVE_SPREAD * place)
		_draw_turned("stick_wave", at, angle, radius * (1.0 - 0.35 * place), opacity * sin(place * PI))


## Picture of the stick at `at`, turned by `angle`; its pixels are parts of the radar `radius`.
func _draw_turned(art: String, at: Vector2, angle: float, radius: float, alpha: float) -> void:
	var picture: Texture2D = _pictures[art]
	draw_set_transform(at, angle, Vector2.ONE * radius * PICTURE_UNIT)
	draw_texture(picture, picture.get_size() * -0.5, Color(1.0, 1.0, 1.0, alpha))
	draw_set_transform(Vector2.ZERO)


func _on_button_pressed(button: TouchLayout.TouchButton) -> void:
	if button == TouchLayout.TouchButton.PAUSE:
		pause_requested.emit()
	elif button == TouchLayout.TouchButton.VIEW:
		view_requested.emit()


## A new layout lets go of every finger, so the camera view, which is switched in flight, must not cause one.
func _on_settings_changed(section: StringName, key: StringName, _value: Variant) -> void:
	if section == &"controls" and key != &"flight_view":
		rebuild_layout()
