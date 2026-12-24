# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Factions of the war (docs/03-architecture.md §4.3). Friendly fire is off by default.
class_name Team
extends RefCounted

## Named `Faction` (not `Side`) to avoid clashing with the global `Side` enum of @GlobalScope.
enum Faction { BLUE = 0, RED = 1, NEUTRAL = 2 }


## True if units of side `a` treat units of side `b` as hostile. NEUTRAL is hostile to nobody and
## nobody treats NEUTRAL as hostile; missions that need neutral targets (target drones) say so
## explicitly through their objectives.
static func is_hostile(a: Faction, b: Faction) -> bool:
	return a != b and a != Faction.NEUTRAL and b != Faction.NEUTRAL
