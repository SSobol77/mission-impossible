# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Figures and armament of an aircraft in the hangar of the slim version (M8-101, docs/20-aircraft-figures.md): what the
## real prototype was, and what fires in the game. Top speed and ceiling are those that the aircraft reaches in flight
## (`HighAir`), with the bought upgrades.
class_name FiguresList
extends GridContainer

## Least width of the captions on wide and on compact screens.
const CAPTION_WIDTH: Vector2 = Vector2(150, 110)
const KMH: float = 3.6
## Languages that write 12.7 as 12,7.
const COMMA: PackedStringArray = ["pl", "ru"]

var _compact: bool


func _init(compact: bool) -> void:
	name = "Figures"
	columns = 2
	theme_type_variation = UiScreenTheme.STATS_GRID
	_compact = compact


## False when nothing is known about `def` (test aircraft): the list stays empty.
func show_aircraft(def: AircraftDef) -> bool:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	var lines: Array[PackedStringArray] = rows(def)
	for line: PackedStringArray in lines:
		var caption: Label = _label(line[0], UiScreenTheme.DIM_NOTE)
		caption.custom_minimum_size.x = CAPTION_WIDTH.y if _compact else CAPTION_WIDTH.x
		caption.size_flags_horizontal = Control.SIZE_FILL
		caption.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		add_child(caption)
		var value: Label = _label(line[1], UiScreenTheme.NOTE)
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_child(value)
	return not lines.is_empty()


func _label(text: String, variation: StringName) -> Label:
	return UiScreenTheme.label(text, UiScreenTheme.small(variation, _compact))


## Caption and value of every line, translated.
static func rows(def: AircraftDef) -> Array[PackedStringArray]:
	var out: Array[PackedStringArray] = []
	var figures: AircraftFiguresDef = AircraftFiguresDef.of(def)
	if figures == null:
		return out
	var air: HighAir = HighAir.of(def)
	var top: String = _text("FIGURE_SPEED_AT") % [roundi(air.top_speed_of(def) * KMH), number(figures.top_speed_height)]
	out.append(_row("FIGURE_PROTOTYPE", figures.prototype))
	out.append(_row("FIGURE_TOP_SPEED", top))
	out.append(_row("FIGURE_LOW_SPEED", _text("FIGURE_SPEED") % roundi(HighAir.low_top_speed(def) * KMH)))
	out.append(_row("FIGURE_CEILING", _text("FIGURE_METRES") % number(air.top)))
	out.append(_row("FIGURE_RANGE", _text("FIGURE_KILOMETRES") % number(figures.range_km)))
	out.append(_row("FIGURE_ENGINE", engine_text(figures)))
	if not figures.front_guns.is_empty() or figures.turret_guns.is_empty():
		out.append(_row("FIGURE_GUNS", guns_text(figures.front_guns)))
	if not figures.turret_guns.is_empty():
		out.append(_row("FIGURE_GUNNERS", guns_text(figures.turret_guns)))
	if figures.bomb_load > 0:
		out.append(_row("FIGURE_BOMBS", _text("FIGURE_KILOGRAMS") % number(figures.bomb_load)))
	if figures.rockets > 0:
		out.append(_row("FIGURE_ROCKETS", str(figures.rockets)))
	out.append(_row("FIGURE_IN_GAME", HangarScreen.weapons_line(def).replace("   ", "\n")))
	return out


static func engine_text(figures: AircraftFiguresDef) -> String:
	var power: String = _text("FIGURE_POWER") % number(figures.engine_power)
	if figures.engine_power <= 0:
		power = _text("FIGURE_THRUST") % decimal(figures.engine_thrust)
	return "%s%s, %s" % ["%d × " % figures.engines if figures.engines > 1 else "", figures.engine, power]


## "2 × 20 mm + 2 × 12.7 mm".
static func guns_text(guns: PackedVector2Array) -> String:
	if guns.is_empty():
		return _text("FIGURE_NONE")
	var parts: PackedStringArray = PackedStringArray()
	for gun: Vector2 in guns:
		parts.append(_text("FIGURE_GUN") % [roundi(gun.x), decimal(gun.y)])
	return " + ".join(parts)


## 12500 as "12 500", with a space that does not break.
static func number(value: float) -> String:
	var digits: String = str(roundi(value))
	return digits if digits.length() < 5 else "%s\u00a0%s" % [digits.left(-3), digits.right(3)]


## At most two decimals, with the decimal mark of the language.
static func decimal(value: float) -> String:
	var text: String = String.num(value, 2).trim_suffix(".0")
	return text.replace(".", ",") if TranslationServer.get_locale().left(2) in COMMA else text


static func _row(caption: String, value: String) -> PackedStringArray:
	return PackedStringArray([_text(caption), value])


static func _text(key: String) -> String:
	return TranslationServer.translate(key)
