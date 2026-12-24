# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Second game process of test_lan_link.gd: finds the host on 127.0.0.1 through discovery, joins it
## and sends every packet back on the channel it came from. Exit code 0 when the host said goodbye.
extends Node

const LIMIT_MS: int = 15000

var _scanner: LanScanner = LanScanner.new()
var _link: EnetTransport


func _ready() -> void:
	if _scanner.start(PackedStringArray(["127.0.0.1"])) != OK:
		get_tree().quit(2)


func _process(_delta: float) -> void:
	if Time.get_ticks_msec() > LIMIT_MS:
		get_tree().quit(3)
		return
	if _link != null:
		_link.poll()
		return
	_scanner.poll()
	if not _scanner.hosts().is_empty():
		var found: LanScanner.Host = _scanner.hosts()[0]
		_scanner.stop()
		_link = EnetTransport.join(found.address, found.info.game_port)
		if _link == null:
			get_tree().quit(4)
			return
		_link.packet_received.connect(_on_packet)
		_link.disconnected.connect(_on_disconnected)


func _on_packet(channel: NetTransport.Channel, bytes: PackedByteArray) -> void:
	_link.send(channel, bytes)


func _on_disconnected(reason: StringName) -> void:
	get_tree().quit(0 if reason == EnetTransport.REASON_QUIT else 5)
