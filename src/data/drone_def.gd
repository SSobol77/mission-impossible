# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Drone behaviour (M4-11, docs/04-aircraft-units.md §5): attached to a drone's AircraftDef
## (`AircraftDef.drone`). Flight values stay in the AircraftDef; this holds what the drone does.
## Values live in the drone's `content/units/drones/*.tres`.
## - TARGET: fixed circuit (AI patrol), no effect.
## - WATCHER: hostile aircraft within `spot_radius_m` for `alert_delay_s` in a row raise an alert:
##   AA guns and AI pilots of its team within `alert_radius_m` aim with `1 + accuracy_bonus` accuracy
##   (aim error divided by it) until the watcher dies.
## - HORNET: pursues hostile aircraft (LOW/MID); contact does `contact_damage` and destroys the drone.
##   Without air targets it dives on hostile ground units within `ground_search_radius_m` and hits
##   them for `ground_dive_damage`.
## - JAMMER: hostile missile seekers within `jam_radius_m` need `lock_time_factor` × the lock time;
##   hostile radars there show noise.
## - RECON: hostile ground units within `reveal_radius_m` show on its team's radar at any range.
class_name DroneDef
extends Resource

enum Kind { TARGET = 0, WATCHER = 1, HORNET = 2, JAMMER = 3, RECON = 4 }

@export var kind: Kind = Kind.TARGET

@export_group("Watcher")
@export_range(0.0, 5000.0, 10.0, "suffix:m") var spot_radius_m: float = 1200.0
@export_range(0.0, 120.0, 0.5, "suffix:s") var alert_delay_s: float = 15.0
@export_range(0.0, 5000.0, 10.0, "suffix:m") var alert_radius_m: float = 1500.0
@export_range(0.0, 2.0, 0.01) var accuracy_bonus: float = 0.25

@export_group("Hornet")
## Pursuit range for hostile aircraft.
@export_range(0.0, 5000.0, 10.0, "suffix:m") var pursuit_range_m: float = 1500.0
## Contact distance added to the target's hit radius.
@export_range(0.5, 50.0, 0.5, "suffix:m") var contact_radius_m: float = 6.0
@export_range(0.0, 500.0, 1.0) var contact_damage: float = 25.0
@export_range(0.0, 5000.0, 10.0, "suffix:m") var ground_search_radius_m: float = 800.0
@export_range(0.0, 500.0, 1.0) var ground_dive_damage: float = 60.0

@export_group("Jammer")
@export_range(0.0, 3000.0, 10.0, "suffix:m") var jam_radius_m: float = 300.0
@export_range(1.0, 10.0, 0.1) var lock_time_factor: float = 2.0

@export_group("Recon")
@export_range(0.0, 3000.0, 10.0, "suffix:m") var reveal_radius_m: float = 400.0


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	match kind:
		Kind.WATCHER:
			if not (spot_radius_m > 0.0) or not (alert_radius_m > 0.0):
				errors.append("watcher: spot_radius_m and alert_radius_m must be > 0")
			if alert_delay_s < 0.0 or accuracy_bonus < 0.0:
				errors.append("watcher: alert_delay_s and accuracy_bonus must be >= 0")
		Kind.HORNET:
			if not (contact_damage > 0.0) or not (pursuit_range_m > 0.0) or not (contact_radius_m > 0.0):
				errors.append("hornet: contact_damage, pursuit_range_m and contact_radius_m must be > 0")
			if ground_dive_damage < 0.0 or ground_search_radius_m < 0.0:
				errors.append("hornet: ground values must be >= 0")
		Kind.JAMMER:
			if not (jam_radius_m > 0.0) or lock_time_factor < 1.0:
				errors.append("jammer: jam_radius_m must be > 0 and lock_time_factor >= 1")
		Kind.RECON:
			if not (reveal_radius_m > 0.0):
				errors.append("recon: reveal_radius_m must be > 0")
	return errors
