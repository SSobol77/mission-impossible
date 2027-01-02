# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## UI-HUD-AMMO (M3-12): weapon icons with counts: gun rounds (∞ = unlimited), missiles, flares,
## bombs (M4-02),
## and the scout's Mark with its cooldown radial (M4-01). Entries the aircraft does not carry are
## hidden.
class_name HudAmmoPanel
extends HBoxContainer

const ICON_SIZE: Vector2 = Vector2(36, 36)
const ENTRIES: Array[StringName] = [&"weapon_mg", &"weapon_missile_ir", &"weapon_flares", &"weapon_bomb"]
## Opacity of a weapon that is not armed.
const RESTING: float = 0.55

## Look of the entries; set before the panel enters the tree.
var icon_size: Vector2 = ICON_SIZE
var count_variation: StringName = UiFlightTheme.COUNT

var _labels: Array[Label] = []
var _groups: Array[HBoxContainer] = []
var _mark: HudCooldownIcon


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme_type_variation = UiTheme.WIDE_ROW
	for icon_name: StringName in ENTRIES:
		var group: HBoxContainer = HBoxContainer.new()
		group.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var icon: TextureRect = TextureRect.new()
		icon.texture = IconSet.texture(icon_name)
		icon.custom_minimum_size = icon_size
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		group.add_child(icon)
		var label: Label = Label.new()
		label.theme_type_variation = count_variation
		group.add_child(label)
		add_child(group)
		_groups.append(group)
		_labels.append(label)
	_mark = HudCooldownIcon.new()
	_mark.name = "Mark"
	_mark.texture = IconSet.texture(&"weapon_mark")
	_mark.custom_minimum_size = icon_size
	_mark.visible = false
	add_child(_mark)


## Counts as text; an empty string hides that entry.
func set_counts(gun: String, missiles: String, flares: String, bombs: String = "") -> void:
	var values: PackedStringArray = [gun, missiles, flares, bombs]
	for i: int in values.size():
		_groups[i].visible = values[i] != ""
		if _labels[i].text != values[i]:
			_labels[i].text = values[i]


## Lights the entry of the weapon that the fire button fires and dims the others; "" lights all.
func show_armed(entry: StringName) -> void:
	for i: int in ENTRIES.size():
		_groups[i].modulate.a = 1.0 if entry == &"" or ENTRIES[i] == entry else RESTING


## Mark cooldown: hidden when the aircraft has no Mark; `ratio` 0 = just used .. 1 = ready.
func set_mark(carried: bool, ratio: float) -> void:
	_mark.visible = carried
	if carried:
		_mark.set_ratio(ratio)


func mark_icon() -> HudCooldownIcon:
	return _mark


## Counts of an aircraft: gun ("∞" when unlimited), missiles, flares and bombs ("" when not carried).
static func counts_of(aircraft: Aircraft) -> PackedStringArray:
	var gun: String = "∞"
	if aircraft.primary_gun != null and aircraft.primary_gun.weapon.ammo > 0:
		gun = str(aircraft.primary_gun.ammo_left)
	var missiles: String = str(aircraft.missile_launcher.ammo_left) if aircraft.missile_launcher != null else ""
	var flares: String = ""
	if aircraft.flare_charges > 0 or aircraft.definition.special_charges > 0:
		flares = str(aircraft.flare_charges)
	var bombs: String = str(aircraft.bomb_bay.ammo_left) if aircraft.bomb_bay != null else ""
	return [gun, missiles, flares, bombs]
