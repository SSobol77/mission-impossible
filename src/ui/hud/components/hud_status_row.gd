# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Band gauge and ammo panel of the status panel: below each other, or side by side with a short band
## caption on touch screens, where the panel must stay below the aircraft in the middle of a low screen.
class_name HudStatusRow
extends BoxContainer

var band: HudBandGauge
var ammo: HudAmmoPanel
var side_by_side: bool = false:
	set(value):
		side_by_side = value
		_apply()


func _init(p_band: HudBandGauge, p_ammo: HudAmmoPanel) -> void:
	band = p_band
	ammo = p_ammo
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(band)
	add_child(ammo)
	_apply()


func _apply() -> void:
	vertical = not side_by_side
	theme_type_variation = UiTheme.WIDE_ROW if side_by_side else &""
	band.compact = side_by_side
