# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Band gauge and ammo panel of the status panel, side by side: the panel must stay below the aircraft in the
## middle of a low screen.
class_name HudStatusRow
extends HBoxContainer

var band: HudBandGauge
var ammo: HudAmmoPanel


func _init(p_band: HudBandGauge, p_ammo: HudAmmoPanel) -> void:
	band = p_band
	ammo = p_ammo
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme_type_variation = UiTheme.WIDE_ROW
	add_child(band)
	add_child(ammo)
