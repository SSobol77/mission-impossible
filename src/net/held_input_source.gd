# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## InputSource that returns the intent its owner set for this tick. The duel polls the real source
## itself, because the tick numbering must go on while the aircraft is destroyed.
class_name HeldInputSource
extends InputSource

var intent: ControlIntent = ControlIntent.neutral()


func poll(_tick: int) -> ControlIntent:
	return intent.copy()
