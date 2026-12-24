# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Private IPv4 addresses and the address code a guest types when discovery finds nothing
## (docs/12-multiplayer.md §2.1).
##
## Code: 7 characters `XXX-XXXX` in Crockford base 32 (no I, L, O, U). 35 bits = 27 bits for the
## address inside the private ranges and the port offset, then 8 bits CRC. Every single wrong
## character is detected.
class_name LanAddress
extends RefCounted

const ALPHABET: String = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
const CODE_LENGTH: int = 7
const GROUP_LENGTH: int = 3
const CRC_BITS: int = 8
const CRC_POLYNOMIAL: int = 0x07
## Private ranges (RFC 1918): first address and size, in the order used by the code:
## 192.168.0.0/16, 172.16.0.0/12, 10.0.0.0/8.
const RANGE_START: Array[int] = [0xC0A80000, 0xAC100000, 0x0A000000]
const RANGE_SIZE: Array[int] = [0x10000, 0x100000, 0x1000000]
## Interfaces that are not a local network: mobile data, VPN and container bridges. Mobile carriers
## hand out private addresses too, and their network must never be probed.
const FOREIGN_INTERFACES: Array[String] = [
	"rmnet", "pdp_ip", "ccmni", "wwan", "ppp", "tun", "utun", "ipsec", "wg", "docker", "veth", "virbr", "br-"
]


## The address as a number, or -1 when `text` is not dotted IPv4.
static func parse(text: String) -> int:
	var parts: PackedStringArray = text.split(".")
	if parts.size() != 4:
		return -1
	var value: int = 0
	for part: String in parts:
		if part.is_empty() or part.length() > 3 or not part.is_valid_int() or part.to_int() < 0 or part.to_int() > 255:
			return -1
		value = value << 8 | part.to_int()
	return value


static func format(address: int) -> String:
	return "%d.%d.%d.%d" % [address >> 24 & 0xFF, address >> 16 & 0xFF, address >> 8 & 0xFF, address & 0xFF]


static func is_private(text: String) -> bool:
	return _index_of(parse(text)) >= 0


## Private or loopback: the only addresses the game talks to on the LAN link.
static func is_local(text: String) -> bool:
	return is_private(text) or parse(text) >> 24 == 127


## Own private addresses on local networks, most likely Wi-Fi ranges first.
static func own_addresses(interfaces: Array[Dictionary]) -> PackedStringArray:
	var found: Array[int] = []
	for entry: Dictionary in interfaces:
		var interface_name: String = entry.get("name", "")
		if _is_foreign(interface_name):
			continue
		var addresses: Array = entry.get("addresses", [])
		for item: Variant in addresses:
			var index: int = _index_of(parse(str(item)))
			if index >= 0 and not found.has(index):
				found.append(index)
	found.sort()
	var out: PackedStringArray = PackedStringArray()
	for index: int in found:
		out.append(format(_address_at(index)))
	return out


## Code for a host at `address`, or "" for an address or port the game does not use.
static func encode(address: String, port: int) -> String:
	var index: int = _index_of(parse(address))
	var offset: int = port - EnetTransport.GAME_PORT
	if index < 0 or offset < 0 or offset >= EnetTransport.PORT_COUNT:
		return ""
	var payload: int = index * EnetTransport.PORT_COUNT + offset
	var bits: int = payload << CRC_BITS | _crc(payload)
	var code: String = ""
	for i: int in CODE_LENGTH:
		code = ALPHABET[bits & 31] + code
		bits >>= 5
	return code.insert(GROUP_LENGTH, "-")


## {"address": String, "port": int}, or an empty dictionary for a mistyped code. Accepts lower
## case, spaces and dashes, and reads O as 0, I and L as 1.
static func decode(code: String) -> Dictionary[String, Variant]:
	var clean: String = code.to_upper().replace("-", "").replace(" ", "")
	clean = clean.replace("O", "0").replace("I", "1").replace("L", "1")
	if clean.length() != CODE_LENGTH:
		return {}
	var bits: int = 0
	for character: String in clean:
		var digit: int = ALPHABET.find(character)
		if digit < 0:
			return {}
		bits = bits << 5 | digit
	var payload: int = bits >> CRC_BITS
	var address: int = _address_at(payload / EnetTransport.PORT_COUNT)
	if address < 0 or _crc(payload) != bits & 0xFF:
		return {}
	return {"address": format(address), "port": EnetTransport.GAME_PORT + payload % EnetTransport.PORT_COUNT}


static func _is_foreign(interface_name: String) -> bool:
	for prefix: String in FOREIGN_INTERFACES:
		if interface_name.begins_with(prefix):
			return true
	return false


## Position of `address` in the concatenated private ranges, or -1.
static func _index_of(address: int) -> int:
	var before: int = 0
	for i: int in RANGE_START.size():
		if address >= RANGE_START[i] and address < RANGE_START[i] + RANGE_SIZE[i]:
			return before + address - RANGE_START[i]
		before += RANGE_SIZE[i]
	return -1


static func _address_at(index: int) -> int:
	var rest: int = index
	for i: int in RANGE_START.size():
		if rest < RANGE_SIZE[i]:
			return RANGE_START[i] + rest
		rest -= RANGE_SIZE[i]
	return -1


static func _crc(payload: int) -> int:
	var crc: int = 0
	for shift: int in [24, 16, 8, 0]:
		crc ^= payload >> shift & 0xFF
		for bit: int in 8:
			crc = (crc << 1 ^ CRC_POLYNOMIAL if crc & 0x80 else crc << 1) & 0xFF
	return crc
