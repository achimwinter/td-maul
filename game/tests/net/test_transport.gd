extends "res://tests/test_case.gd"
## Transport-Abstraktion (LoopbackTransport), Wire-Format und Copy/Paste-Codes.

func _pump(hub: LoopbackHub, ts: Array, steps: int) -> void:
	for i in steps:
		hub.step()
		for t in ts:
			t.poll()

func test_loopback_delivers_with_latency() -> void:
	var hub := LoopbackHub.new()
	hub.latency = 3
	var host := hub.create_host()
	var cl := hub.create_client()
	assert_eq(cl.local_id, 2)
	assert_true(host.is_host() and not cl.is_host())
	assert_eq(host.peers(), [2] as Array[int])
	var got := []
	host.message.connect(func(from: int, d: PackedByteArray): got.append([from, d.get_string_from_utf8()]))
	cl.send(1, "hallo".to_utf8_buffer())
	_pump(hub, [host, cl], 2)
	assert_eq(got.size(), 0, "noch nicht zugestellt")
	_pump(hub, [host, cl], 1)
	assert_eq(got, [[2, "hallo"]])

func test_loopback_keeps_order_with_jitter() -> void:
	var hub := LoopbackHub.new(7)
	hub.jitter = 5
	var host := hub.create_host()
	var cl := hub.create_client()
	var got := []
	cl.message.connect(func(_f: int, d: PackedByteArray): got.append(d[0]))
	for i in 20:
		host.send(2, PackedByteArray([i]))
	_pump(hub, [host, cl], 20)
	var expected := []
	for i in 20:
		expected.append(i)
	assert_eq(got, expected)

func test_loopback_can_reorder() -> void:
	var hub := LoopbackHub.new(3)
	hub.jitter = 6
	hub.keep_order = false
	var host := hub.create_host()
	var cl := hub.create_client()
	var got := []
	cl.message.connect(func(_f: int, d: PackedByteArray): got.append(d[0]))
	for i in 20:
		host.send(2, PackedByteArray([i]))
	_pump(hub, [host, cl], 20)
	assert_eq(got.size(), 20)
	var sorted := got.duplicate()
	sorted.sort()
	assert_ne(got, sorted, "Reihenfolge sollte vertauscht sein")

func test_loopback_disconnect() -> void:
	var hub := LoopbackHub.new()
	var host := hub.create_host()
	var cl := hub.create_client()
	var lost := []
	host.peer_disconnected.connect(func(p: int): lost.append(p))
	cl.close()
	assert_eq(lost, [2])
	assert_eq(host.peers().size(), 0)

func test_wire_roundtrip_and_rejects_garbage() -> void:
	var msg := {"k": "in", "t": 5, "c": [{"x": 1}]}
	assert_eq(Wire.decode(Wire.encode(msg)), msg)
	assert_true(Wire.decode(PackedByteArray([1, 2, 3])).is_empty())
	assert_true(Wire.decode(var_to_bytes([1, 2])).is_empty())
	assert_true(Wire.decode(var_to_bytes({"nok": 1})).is_empty())
	assert_true(Wire.decode(PackedByteArray()).is_empty())

func test_command_wire_roundtrip() -> void:
	CommandCatalog.register_all()
	var cmds: Array = [
		BuildCommand.make(1, 12, 3, "single", Vector2i(30, 27)),
		SellCommand.make(1, 12, 4, Vector2i(31, 27)),
		BuildCommand.make(1, 12, 5, "area", Vector2i(32, 27)),
	]
	var back := Wire.decode(Wire.encode({"k": "in", "c": Wire.encode_commands(cmds)}))
	var out := Wire.decode_commands(back["c"], 1, 12)
	assert_eq(out.size(), 3)
	for i in 3:
		assert_eq(out[i].to_dict(), cmds[i].to_dict())
	assert_eq((out[0] as BuildCommand).cell, Vector2i(30, 27))

func test_decode_commands_overrides_origin_and_drops_garbage() -> void:
	CommandCatalog.register_all()
	var forged := BuildCommand.make(0, 99, 1, "single", Vector2i(1, 1)).to_dict()
	var arr := [forged, {"t": "gibtsnicht", "s": 1}, {"nix": 1}, 5]
	var out := Wire.decode_commands(arr, 3, 42)
	assert_eq(out.size(), 1)
	assert_eq(out[0].player_id, 3)
	assert_eq(out[0].tick, 42)

func test_copy_paste_code_roundtrip() -> void:
	var sdp := "v=0\r\no=- 123 2 IN IP4 127.0.0.1\r\n".repeat(20)
	var msg := {"from": 1, "to": 2, "type": "offer", "sdp": sdp,
		"ice": [["0", 0, "candidate:1 1 udp 2113937151 192.168.0.2 5000 typ host"]]}
	var code := CopyPasteSignaling.encode(msg)
	assert_true(code.begins_with("TDR1:"))
	var back := CopyPasteSignaling.decode("  " + code.insert(10, "\n") + " \n")
	assert_eq(back["sdp"], sdp)
	assert_eq(back["to"], 2)
	assert_eq(back["ice"].size(), 1)

func test_copy_paste_rejects_bad_codes() -> void:
	assert_true(CopyPasteSignaling.decode("").is_empty())
	assert_true(CopyPasteSignaling.decode("hallo welt").is_empty())
	assert_true(CopyPasteSignaling.decode("TDR1:AAAA").is_empty())
	assert_true(CopyPasteSignaling.decode("TDR1:!!!!").is_empty())

func test_copy_paste_signaling_emits() -> void:
	var a := CopyPasteSignaling.new()
	var b := CopyPasteSignaling.new()
	var got := []
	a.code_ready.connect(func(to: int, code: String): got.append([to, code]))
	b.signal_received.connect(func(from: int, m: Dictionary): got.append([from, m["type"]]))
	a.send_signal(2, {"from": 1, "to": 2, "type": "offer", "sdp": "x", "ice": []})
	assert_eq(got[0][0], 2)
	assert_eq(b.submit_code(got[0][1]), "")
	assert_eq(got[1], [1, "offer"])
	assert_ne(b.submit_code("kaputt"), "")

func test_webrtc_availability_check_does_not_crash() -> void:
	# Auf Desktop ohne webrtc-native false, im Web true; wichtig: kein Absturz/Fehler.
	var ok := WebRtcTransport.is_available()
	assert_true(ok is bool)
