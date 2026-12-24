# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Input source that never produces input (cutscenes, disconnected controller, headless tests).
class_name NullInputSource
extends InputSource


func poll(_tick: int) -> ControlIntent:
	return ControlIntent.neutral()
