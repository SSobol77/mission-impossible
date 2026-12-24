# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Address code and private-range rules of the LAN link (M9-03).
extends GdUnitTestSuite

const SAMPLES: Array[String] = [
	"192.168.0.1",
	"192.168.255.254",
	"172.16.0.1",
	"172.20.10.1",
	"172.31.255.254",
	"10.0.0.1",
	"10.255.255.254",
]


func test_code_round_trip_covers_every_private_range_and_port() -> void:
	for address: String in SAMPLES:
		for port: int in range(EnetTransport.GAME_PORT, EnetTransport.GAME_PORT + EnetTransport.PORT_COUNT):
			var code: String = LanAddress.encode(address, port)
			assert_int(code.length()).is_equal(8)
			var decoded: Dictionary[String, Variant] = LanAddress.decode(code)
			assert_dict(decoded).is_equal({"address": address, "port": port})


func test_public_addresses_and_foreign_ports_have_no_code() -> void:
	for address: String in ["8.8.8.8", "172.15.0.1", "172.32.0.1", "192.169.0.1", "11.0.0.1", "127.0.0.1", "x", ""]:
		assert_str(LanAddress.encode(address, EnetTransport.GAME_PORT)).is_empty()
	assert_str(LanAddress.encode("192.168.1.2", 80)).is_empty()


func test_every_single_wrong_character_is_rejected() -> void:
	var accepted: int = 0
	for address: String in SAMPLES:
		var code: String = LanAddress.encode(address, EnetTransport.GAME_PORT).replace("-", "")
		for i: int in code.length():
			for character: String in LanAddress.ALPHABET:
				if character != code[i]:
					var wrong: String = code.substr(0, i) + character + code.substr(i + 1)
					accepted += 0 if LanAddress.decode(wrong).is_empty() else 1
	assert_int(accepted).is_equal(0)


func test_code_input_is_forgiving() -> void:
	# 192.168.0.1 encodes with zeros and ones, the characters people mix up.
	var code: String = LanAddress.encode("192.168.0.1", EnetTransport.GAME_PORT)
	var typed: String = " " + code.to_lower().replace("0", "o").replace("1", "l").replace("-", " ")
	assert_dict(LanAddress.decode(typed)).is_equal(LanAddress.decode(code))
	assert_dict(LanAddress.decode(code)).is_not_empty()
	for bad: String in ["", "ABC", "UUU-UUUU", code + "0", "🎮🎮🎮-🎮🎮🎮🎮"]:
		assert_dict(LanAddress.decode(bad)).is_empty()


func test_parse_accepts_only_dotted_ipv4() -> void:
	assert_int(LanAddress.parse("192.168.1.20")).is_equal(0xC0A80114)
	for bad: String in ["1.2.3", "1.2.3.4.5", "256.1.1.1", "-1.2.3.4", "a.b.c.d", "1..2.3", "fe80::1"]:
		assert_int(LanAddress.parse(bad)).is_equal(-1)


func test_own_addresses_skip_mobile_data_and_vpn() -> void:
	var interfaces: Array[Dictionary] = [
		{"name": "rmnet_data0", "addresses": ["10.44.1.7"]},
		{"name": "pdp_ip0", "addresses": ["10.9.9.9"]},
		{"name": "docker0", "addresses": ["172.17.0.1"]},
		{"name": "lo", "addresses": ["127.0.0.1", "::1"]},
		{"name": "eth0", "addresses": ["10.0.0.5", "fe80::1"]},
		{"name": "wlan0", "addresses": ["192.168.1.20", "8.8.8.8"]},
	]
	assert_array(LanAddress.own_addresses(interfaces)).is_equal(PackedStringArray(["192.168.1.20", "10.0.0.5"]))


func test_sweep_stays_inside_the_own_private_network() -> void:
	var targets: PackedStringArray = LanScanner.sweep_targets("192.168.1.20")
	assert_int(targets.size()).is_equal(253)
	assert_bool(targets.has("192.168.1.20")).is_false()
	for target: String in targets:
		assert_bool(target.begins_with("192.168.1.")).is_true()
	assert_array(LanScanner.sweep_targets("8.8.8.8")).is_empty()


func test_beacon_round_trip_and_refusals() -> void:
	var beacon: LanBeacon = LanBeacon.new()
	beacon.kind = LanBeacon.Kind.REPLY
	beacon.nonce = 0xFFEEDDCC
	beacon.build_id = 1
	beacon.content_hash = 0x80000001
	beacon.game_port = 47621
	beacon.is_busy = true
	beacon.call_sign = 12
	var bytes: PackedByteArray = beacon.encode()
	assert_int(bytes.size()).is_equal(LanBeacon.BYTES)
	assert_array(LanBeacon.decode(bytes).encode()).is_equal(bytes)
	for size: int in LanBeacon.BYTES:
		assert_object(LanBeacon.decode(bytes.slice(0, size))).is_null()
	bytes[3] = 9
	assert_object(LanBeacon.decode(bytes)).is_null()
