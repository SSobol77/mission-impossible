# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## LAN link over real sockets on 127.0.0.1 (M9-03): ENet transport contract and discovery.
## The second process of the two-process case is tests/support/lan_peer.tscn.
extends GdUnitTestSuite

const WAIT_MS: int = 3000
const PROCESS_WAIT_MS: int = 15000

var _packets: Array[PackedByteArray] = []
var _channels: Array[NetTransport.Channel] = []
var _reasons: Array[StringName] = []


func before_test() -> void:
	_packets = []
	_channels = []
	_reasons = []


func _on_packet(channel: NetTransport.Channel, bytes: PackedByteArray) -> void:
	_channels.append(channel)
	_packets.append(bytes)


func _on_disconnected(reason: StringName) -> void:
	_reasons.append(reason)


## Polls all transports until `done` or the time limit; returns whether `done` became true.
func _pump(transports: Array[EnetTransport], done: Callable, limit_ms: int = WAIT_MS) -> bool:
	var deadline: int = Time.get_ticks_msec() + limit_ms
	while Time.get_ticks_msec() < deadline:
		for transport: EnetTransport in transports:
			transport.poll()
		if done.call():
			return true
		OS.delay_msec(2)
	return false


func _linked_pair() -> Array[EnetTransport]:
	var host: EnetTransport = EnetTransport.host()
	var guest: EnetTransport = EnetTransport.join("127.0.0.1", host.port())
	var pair: Array[EnetTransport] = [host, guest]
	assert_bool(_pump(pair, func() -> bool: return host.is_link_up() and guest.is_link_up())).is_true()
	return pair


func _finish(pair: Array[EnetTransport]) -> void:
	pair[1].close(EnetTransport.REASON_QUIT)
	assert_bool(_pump(pair, func() -> bool: return pair[0].is_finished() and pair[1].is_finished())).is_true()


func test_packets_travel_on_both_channels() -> void:
	var pair: Array[EnetTransport] = _linked_pair()
	pair[0].packet_received.connect(_on_packet)
	var bytes: PackedByteArray = NetCodec.encode(NetMessage.Ready.new())
	assert_int(pair[1].send(NetTransport.Channel.RELIABLE, bytes)).is_equal(OK)
	assert_int(pair[1].send(NetTransport.Channel.UNRELIABLE, bytes)).is_equal(OK)
	assert_bool(_pump(pair, func() -> bool: return _packets.size() == 2)).is_true()
	assert_array(_channels).contains([NetTransport.Channel.RELIABLE, NetTransport.Channel.UNRELIABLE])
	assert_array(_packets[0]).is_equal(bytes)
	var large: PackedByteArray = PackedByteArray()
	large.resize(NetTransport.MAX_PACKET_BYTES + 1)
	assert_int(pair[1].send(NetTransport.Channel.RELIABLE, large)).is_equal(ERR_INVALID_PARAMETER)
	_finish(pair)


func test_close_delivers_queued_packets_and_the_reason() -> void:
	var pair: Array[EnetTransport] = _linked_pair()
	pair[0].packet_received.connect(_on_packet)
	pair[0].disconnected.connect(_on_disconnected)
	pair[1].send(NetTransport.Channel.RELIABLE, NetCodec.encode(NetMessage.Bye.new()))
	_finish(pair)
	assert_int(_packets.size()).is_equal(1)
	assert_array(_reasons).is_equal([EnetTransport.REASON_QUIT])
	assert_int(pair[1].send(NetTransport.Channel.RELIABLE, PackedByteArray([1]))).is_equal(ERR_UNAVAILABLE)


func test_second_guest_is_refused_as_busy() -> void:
	var pair: Array[EnetTransport] = _linked_pair()
	var late: EnetTransport = EnetTransport.join("127.0.0.1", pair[0].port())
	late.disconnected.connect(_on_disconnected)
	var all: Array[EnetTransport] = [pair[0], pair[1], late]
	assert_bool(_pump(all, func() -> bool: return late.is_finished())).is_true()
	assert_array(_reasons).is_equal([EnetTransport.REASON_BUSY])
	assert_bool(pair[0].is_link_up() and pair[1].is_link_up()).is_true()
	_finish(pair)


func test_second_host_uses_the_next_port_and_join_checks_its_target() -> void:
	var first: EnetTransport = EnetTransport.host()
	var second: EnetTransport = EnetTransport.host()
	assert_int(second.port()).is_equal(first.port() + 1)
	first.close(EnetTransport.REASON_QUIT)
	second.close(EnetTransport.REASON_QUIT)
	assert_bool(first.is_finished() and second.is_finished()).is_true()
	assert_object(EnetTransport.join("8.8.8.8", EnetTransport.GAME_PORT)).is_null()
	assert_object(EnetTransport.join("127.0.0.1", 80)).is_null()


func test_two_processes_find_each_other_and_use_both_channels() -> void:
	var announcer: LanAnnouncer = LanAnnouncer.new()
	assert_int(announcer.start()).is_equal(OK)
	var host: EnetTransport = EnetTransport.host()
	announcer.info.game_port = host.port()
	host.packet_received.connect(_on_packet)
	var project: String = ProjectSettings.globalize_path("res://")
	var arguments: PackedStringArray = ["--headless", "--path", project, "res://tests/support/lan_peer.tscn"]
	var process: int = OS.create_process(OS.get_executable_path(), arguments)
	assert_int(process).is_greater(0)
	var only_host: Array[EnetTransport] = [host]
	var linked: Callable = func() -> bool:
		announcer.poll()
		return host.is_link_up()
	assert_bool(_pump(only_host, linked, PROCESS_WAIT_MS)).is_true()
	var bytes: PackedByteArray = NetCodec.encode(NetMessage.Ready.new())
	host.send(NetTransport.Channel.RELIABLE, bytes)
	host.send(NetTransport.Channel.UNRELIABLE, bytes)
	assert_bool(_pump(only_host, func() -> bool: return _packets.size() == 2)).is_true()
	assert_array(_channels).contains([NetTransport.Channel.RELIABLE, NetTransport.Channel.UNRELIABLE])
	assert_array(_packets).is_equal([bytes, bytes])
	host.close(EnetTransport.REASON_QUIT)
	var ended: Callable = func() -> bool: return host.is_finished() and not OS.is_process_running(process)
	assert_bool(_pump(only_host, ended, PROCESS_WAIT_MS)).is_true()
	assert_int(OS.get_process_exit_code(process)).is_equal(0)
	announcer.stop()


func test_scanner_finds_an_announced_host_and_its_changes() -> void:
	var announcer: LanAnnouncer = LanAnnouncer.new()
	assert_int(announcer.start()).is_equal(OK)
	announcer.info.game_port = EnetTransport.GAME_PORT + 2
	announcer.info.call_sign = 5
	var scanner: LanScanner = LanScanner.new()
	assert_int(scanner.start(PackedStringArray(["127.0.0.1"]))).is_equal(OK)
	assert_bool(_scan_until(announcer, scanner, func() -> bool: return scanner.hosts().size() == 1)).is_true()
	var found: LanScanner.Host = scanner.hosts()[0]
	assert_str(found.address).is_equal("127.0.0.1")
	assert_int(found.info.game_port).is_equal(EnetTransport.GAME_PORT + 2)
	assert_int(found.info.call_sign).is_equal(5)
	announcer.info.is_busy = true
	var busy: Callable = func() -> bool: return scanner.hosts()[0].info.is_busy
	assert_bool(_scan_until(announcer, scanner, busy, LanScanner.SWEEP_INTERVAL_MS + WAIT_MS)).is_true()
	announcer.stop()
	var sent: int = scanner.probes_sent
	scanner.stop()
	for i: int in 10:
		scanner.poll()
	assert_int(scanner.probes_sent).is_equal(sent)
	assert_bool(scanner.is_running()).is_false()


func test_scanner_needs_a_local_network() -> void:
	var scanner: LanScanner = LanScanner.new()
	assert_int(scanner.start(PackedStringArray(["8.8.8.8"]))).is_equal(ERR_UNAVAILABLE)
	assert_int(scanner.start(PackedStringArray())).is_equal(ERR_UNAVAILABLE)


func _scan_until(announcer: LanAnnouncer, scanner: LanScanner, done: Callable, limit_ms: int = WAIT_MS) -> bool:
	var deadline: int = Time.get_ticks_msec() + limit_ms
	while Time.get_ticks_msec() < deadline:
		announcer.poll()
		scanner.poll()
		if done.call():
			return true
		OS.delay_msec(2)
	return false
