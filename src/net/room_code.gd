# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Room code of an internet duel: 6 characters of LanAddress.ALPHABET, drawn by the signalling service
## (docs/12-multiplayer.md §2.2). There is no check digit: the service answers for a mistyped code.
class_name RoomCode
extends RefCounted

const LENGTH: int = 6
const GROUP_LENGTH: int = 3


static func is_valid(code: String) -> bool:
	if code.length() != LENGTH:
		return false
	for character: String in code:
		if not LanAddress.ALPHABET.contains(character):
			return false
	return true


## The code as players read it aloud: `XXX-XXX`.
static func format(code: String) -> String:
	return code.insert(GROUP_LENGTH, "-")
