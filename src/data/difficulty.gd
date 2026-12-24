# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Mission difficulty presets (docs/04-aircraft-units.md §2). Numbers that depend on difficulty are
## balance data indexed by this enum inside the unit/AI definitions, never constants in code.
class_name Difficulty
extends RefCounted

enum Level { RECRUIT = 0, PILOT = 1, ACE = 2 }

const COUNT: int = 3


static func is_valid(value: int) -> bool:
	return value >= Level.RECRUIT and value <= Level.ACE


static func name_of(level: Level) -> String:
	return Level.keys()[level]
