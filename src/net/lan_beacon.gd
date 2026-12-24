# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Fixed-size datagram of LAN discovery: a guest's PROBE and the host's REPLY to it
## (docs/12-multiplayer.md §2.1). Both have the same size, so a host never amplifies traffic.
class_name LanBeacon
extends RefCounted

enum Kind { PROBE = 1, REPLY = 2 }

const BYTES: int = 24
const MAGIC: int = 0x4453  # "SD"
const DISCOVERY_PORT: int = 47619

var kind: Kind = Kind.PROBE
var protocol_version: int = NetCodec.PROTOCOL_VERSION
## Random number of the search; the reply repeats it, so unrelated or forged replies are ignored.
var nonce: int = 0
var build_id: int = 0
var content_hash: int = 0
var game_port: int = 0
var is_busy: bool = false
var call_sign: int = 0


func encode() -> PackedByteArray:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(BYTES)
	bytes.encode_u16(0, MAGIC)
	bytes.encode_u8(2, protocol_version)
	bytes.encode_u8(3, kind)
	bytes.encode_u32(4, nonce)
	bytes.encode_u32(8, build_id)
	bytes.encode_u32(12, content_hash)
	bytes.encode_u16(16, game_port)
	bytes.encode_u8(18, 1 if is_busy else 0)
	bytes.encode_u8(19, call_sign)
	return bytes


## The beacon, or null for anything else. The protocol version may differ: the guest then shows
## which side needs an update. This layout therefore stays the same in every version.
static func decode(bytes: PackedByteArray) -> LanBeacon:
	if bytes.size() != BYTES or bytes.decode_u16(0) != MAGIC:
		return null
	var kind_raw: int = bytes.decode_u8(3)
	if kind_raw != Kind.PROBE and kind_raw != Kind.REPLY:
		return null
	var beacon: LanBeacon = LanBeacon.new()
	beacon.protocol_version = bytes.decode_u8(2)
	beacon.kind = kind_raw as Kind
	beacon.nonce = bytes.decode_u32(4)
	beacon.build_id = bytes.decode_u32(8)
	beacon.content_hash = bytes.decode_u32(12)
	beacon.game_port = bytes.decode_u16(16)
	beacon.is_busy = bytes.decode_u8(18) != 0
	beacon.call_sign = bytes.decode_u8(19)
	return beacon
