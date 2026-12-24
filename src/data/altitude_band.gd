# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Altitude bands of the 2.5D world (docs/01-game-design.md, docs/03-architecture.md §4.2).
##
## Aircraft never fly at arbitrary heights: they occupy one of three discrete bands and move between
## adjacent bands with an eased transition (FlightModel). Hit rules compare bands, not heights.
## This class only holds the enum and pure helpers; band heights are balance data and live in
## `AltitudeBandsDef` resources (`content/flight/altitude_bands.tres`).
class_name AltitudeBand
extends RefCounted

enum Band { LOW = 0, MID = 1, HIGH = 2 }

const LOWEST: Band = Band.LOW
const HIGHEST: Band = Band.HIGH
const COUNT: int = 3


## True if `value` is a valid `Band` ordinal.
static func is_valid(value: int) -> bool:
	return value >= LOWEST and value <= HIGHEST


## Band reached by stepping `direction` (-1 down, +1 up) from `band`, clamped to LOW..HIGH.
static func step(band: Band, direction: int) -> Band:
	var target: int = clampi(int(band) + signi(direction), LOWEST, HIGHEST)
	return target as Band


## Absolute band distance (0 = same band). Used by hit rules: guns need 0, missiles ≤ 1.
static func distance(a: Band, b: Band) -> int:
	return absi(int(a) - int(b))


## Stable upper-case name for logs and save files ("LOW", "MID", "HIGH").
static func name_of(band: Band) -> String:
	return Band.keys()[band]
