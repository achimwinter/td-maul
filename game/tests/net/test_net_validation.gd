extends "res://tests/test_case.gd"
## Haertung der Netzschicht (#74-#77): Richtungs-Whitelist, Duplikate, Payload-Schema, Limits.

var _rules: Dictionary = Registry.load_json("res://data/maul/rules.json")
var _shop: Dictionary = Registry.load_dir("res://data/maul/shop")

class Rig:
	extends RefCounted
	var hub: LoopbackHub
	var host: LockstepSession
	var client: LockstepSession
	var th: LoopbackTransport
	var tc: LoopbackTransport
	var fails: Array = []

func _rig() -> Rig:
	var r := Rig.new()
	r.hub = LoopbackHub.new(5)
	var content := ModeRegistry.default_mode().content_hash(_rules, _shop)
	r.th = r.hub.create_host()
	r.tc = r.hub.create_client()
	r.host = LockstepSession.new(r.th, content)
	r.client = LockstepSession.new(r.tc, content)
	for s in [r.host, r.client]:
		var ss: LockstepSession = s
		ss.started.connect(func(info: Dictionary): ss.attach_world(LockstepSession.build_world(info)))
		ss.failed.connect(func(t: String): r.fails.append(t))
	return r

func _pump(r: Rig, n := 10) -> void:
	for i in n:
		r.hub.step()
		r.host.poll()
		r.client.poll()

func _started(r: Rig) -> void:
	_pump(r)
	r.host.host_start(1, _rules.duplicate(true), _shop, 4)
	_pump(r)

func _play(r: Rig, ticks: int) -> void:
	for i in ticks * 4:
		r.hub.step()
		r.host.poll()
		r.client.poll()
		if r.host.world.tick < ticks:
			r.host.try_step()
		if r.client.world.tick < ticks:
			r.client.try_step()
		if r.host.world.tick >= ticks and r.client.world.tick >= ticks:
			return

func _raw(t: Transport, msg: Dictionary) -> void:
	t.send(1 if not t.is_host() else 2, Wire.encode(msg))

func test_client_cannot_send_host_only_messages() -> void:
	var r := _rig()
	_pump(r)
	_raw(r.tc, {"k": "welcome", "p": 3, "players": [0, 1, 2, 3]})
	_raw(r.tc, {"k": "roster", "players": [0, 1, 2, 3]})
	_raw(r.tc, {"k": "reject", "reason": "x"})
	_raw(r.tc, {"k": "start", "info": {}})
	_pump(r)
	assert_eq(r.host.players, [0, 1] as Array[int])
	assert_eq(r.host.local_player(), 0)
	assert_true(r.fails.is_empty(), str(r.fails))
	assert_true(r.host.dropped_messages >= 4)

func test_host_messages_only_from_host_direction() -> void:
	var r := _rig()
	_pump(r)
	_raw(r.th, {"k": "hello", "v": 1, "content": 1})   # Client darf keinen hello vom Host akzeptieren
	_raw(r.th, {"k": "snap_req", "t": 0})
	_pump(r)
	assert_true(r.client.dropped_messages >= 2)
	assert_true(r.fails.is_empty())

func test_duplicate_seq_in_frame_is_dropped_not_fatal() -> void:
	var r := _rig()
	_started(r)
	var cell: Vector2i = MazeUtil.cell_near_path(r.client.world, 3)
	var c := BuildCommand.make(1, 0, 7, "single", cell).to_dict()
	var t: int = r.host.world.tick + 6
	_raw(r.tc, {"k": "in", "p": 1, "t": t, "c": [c, c.duplicate()]})
	_play(r, 80)
	assert_true(r.fails.is_empty(), str(r.fails))
	assert_eq(r.host.phase, LockstepSession.Phase.RUNNING)
	assert_eq(r.host.world.state_hash(), r.client.world.state_hash())

func test_decode_commands_dedup_and_schema() -> void:
	var good := BuildCommand.make(0, 0, 1, "single", Vector2i(3, 4)).to_dict()
	assert_eq(Wire.decode_commands([good, good.duplicate()], 1, 5).size(), 1)
	var bad := [
		{"t": "build", "s": 1, "cx": 1, "cy": 1},                       # i fehlt
		{"t": "build", "s": 2, "i": "single", "cx": "a", "cy": 1},      # falscher Typ
		{"t": "sell", "s": 3, "cx": "x", "cy": 1},
		{"t": "sell", "s": 4},
		{"t": "upgrade", "s": 8, "cx": 1},
		{"t": "upgrade", "s": 9, "cx": 1, "cy": 1e12},
		{"t": "keep", "s": 10, "cx": 1, "cy": 1},      # entfernte Commands (ADR-0022)
		{"t": "combine", "s": 11, "cx": 1, "cy": 1, "ox": 2, "oy": 1},
		{"t": "build", "s": 5, "i": "x".repeat(500), "cx": 1, "cy": 1}, # zu lang
		{"t": "build", "s": "6", "i": "single", "cx": 1, "cy": 1},
		{"t": "unbekannt", "s": 7},
		[1, 2], 5, null,
	]
	assert_eq(Wire.decode_commands(bad, 1, 5).size(), 0)

func test_every_registered_command_type_passes_the_wire() -> void:
	## Einzige Quelle (#108): Command-Klasse. Jeder registrierte Typ muss ein Beispiel haben und
	## unveraendert durch Wire (Encode -> Decode) laufen. Neuer Command => Beispiel hier ergaenzen.
	Command._registry.clear()   # andere Tests registrieren Test-Commands (Reihenfolge-unabhaengig)
	CommandCatalog.register_all()
	var samples := [
		BuildCommand.make(0, 0, 0, "single", Vector2i(3, 4)),
		SellCommand.make(0, 0, 1, Vector2i(5, 5)),
		ReadyCommand.make(0, 0, 3, true),
		UpgradeCommand.make(0, 0, 4, Vector2i(6, 6)),
		UpgradeCommand.make(0, 0, 5, Vector2i(6, 6), "b"),
		RelicCommand.make(0, 0, 6, 1),
	]
	var types := {}
	for c in samples:
		types[c.type_name()] = true
		var back := Wire.decode_commands(Wire.encode_commands([c]), 0, 0)
		assert_eq(back.size(), 1, "Typ %s ueberlebt den Wire-Roundtrip" % c.type_name())
		if back.size() == 1:
			assert_eq(back[0].to_dict(), c.to_dict())
	for t in Command._registry:
		assert_true(types.has(t), "registrierter Typ %s ohne Beispiel in diesem Test" % t)
	assert_eq(types.size(), Command._registry.size())

func test_negative_seq_rejected_on_wire() -> void:
	var d := BuildCommand.make(0, 0, -1, "single", Vector2i(3, 4)).to_dict()
	assert_eq(Wire.decode_commands([d], 1, 5).size(), 0)

func test_invalid_local_command_not_executed_locally_either() -> void:
	var r := _rig()
	_started(r)
	r.host.submit_local(BuildCommand.make(0, 0, 0, "single", Vector2i(999999, 1)))   # Nutzdaten ausser Bereich
	r.host.submit_local(BuildCommand.make(0, 0, 0, "single", Vector2i(5, 5)))
	_play(r, 30)
	assert_true(r.fails.is_empty(), str(r.fails))
	assert_eq(r.host.world.state_hash(), r.client.world.state_hash())
	assert_eq(r.host.world.buildings.size(), r.client.world.buildings.size())

func test_too_many_commands_per_frame_dropped() -> void:
	var r := _rig()
	_started(r)
	var cmds := []
	for i in 40:
		cmds.append(SellCommand.make(1, 0, i, Vector2i(5, 5)).to_dict())
	_raw(r.tc, {"k": "in", "p": 1, "t": r.host.world.tick + 6, "c": cmds})
	_pump(r, 3)
	assert_true(r.host.dropped_messages >= 1)

func test_hash_flood_is_bounded() -> void:
	var r := _rig()
	_started(r)
	for i in 500:
		_raw(r.tc, {"k": "hash", "p": 1, "t": i * 7919 + 1, "h": i})
	_pump(r, 3)
	assert_true(r.host._peer_hash.size() <= 1, "size %d" % r.host._peer_hash.size())

func test_snap_req_rate_limited() -> void:
	var r := _rig()
	_started(r)
	var got := [0]
	r.tc.message.connect(func(_p, d): if Wire.decode(d).get("k") == "snap": got[0] += 1)
	r.client.phase = LockstepSession.Phase.RESYNC
	for i in 5:
		_raw(r.tc, {"k": "snap_req", "t": 0})
	_pump(r, 6)
	var n_chunks_one: int = got[0]
	assert_true(n_chunks_one >= 1)
	assert_true(r.host.dropped_messages >= 4)

func test_malformed_start_and_snapshot_rejected() -> void:
	var r := _rig()
	_pump(r)
	_raw(r.th, {"k": "start", "info": {"seed": 1, "delay": 0, "content": 1, "rules": {}, "shop": {}, "players": [0, 1]}})
	_pump(r)
	assert_eq(r.client.phase, LockstepSession.Phase.FAILED)
	var r2 := _rig()
	_started(r2)
	r2.client.phase = LockstepSession.Phase.RESYNC
	_raw(r2.th, {"k": "snap", "id": 1, "i": 0, "n": 100000, "size": 10, "tick": 0, "h": 0, "d": PackedByteArray([1])})
	_pump(r2)
	assert_eq(r2.client.phase, LockstepSession.Phase.FAILED)

func test_resync_timeout_fails() -> void:
	var r := _rig()
	_started(r)
	r.client.phase = LockstepSession.Phase.RESYNC
	r.client._resync_since = -100000
	r.client.poll()
	assert_eq(r.client.phase, LockstepSession.Phase.FAILED)

func test_signaling_rejects_wrong_types_without_error() -> void:
	var base := {"from": 1, "to": 2, "type": "offer", "sdp": "x", "ice": []}
	for variant in [{"from": [1]}, {"to": {"a": 1}}, {"type": ["offer"]}, {"sdp": 5}, {"from": "1"}]:
		var m := base.duplicate()
		m.merge(variant, true)
		assert_true(CopyPasteSignaling.decode(CopyPasteSignaling.encode(m)).is_empty(), str(variant))
	var m2 := base.duplicate()
	m2["ice"] = [["0", [1], "c"], ["0", 0, "ok"], 5, ["0", 0]]
	var back := CopyPasteSignaling.decode(CopyPasteSignaling.encode(m2))
	assert_eq(back["ice"].size(), 1)
	assert_true(CopyPasteSignaling.decode("TDR1:" + "A".repeat(100000)).is_empty())

# --- Lebenszyklus (#78, #80) ---------------------------------------------------------------
func test_build_mismatch_gives_clear_message() -> void:
	var r := _rig()
	r.client.build_id = "9.9.9+abc"
	_pump(r)
	assert_eq(r.fails.size(), 1)
	assert_true(str(r.fails[0]).contains("version"), str(r.fails))
	assert_eq(r.host.players, [0] as Array[int])

func test_game_over_reaches_ended_via_poll() -> void:
	var r := _rig()
	_started(r)
	var got := [0]
	r.host.ended.connect(func(): got[0] += 1)
	r.host.world.lives = 0   # Runner ruft try_step bei Game Over nicht mehr auf
	r.host.poll()
	assert_eq(r.host.phase, LockstepSession.Phase.ENDED)
	assert_eq(got[0], 1)
	assert_true(not r.host.try_step())

func test_waiting_for_names_missing_players() -> void:
	var r := _rig()
	_started(r)
	for i in 30:
		r.hub.step()
		r.host.poll()
		r.host.try_step()   # Client steppt nicht
	assert_eq(r.host.waiting_for(), [1] as Array[int])

func test_lost_peer_still_drains_known_inputs_then_pauses() -> void:
	var r := _rig()
	_started(r)
	_play(r, 20)
	r.tc.close()
	_pump(r, 3)
	var t0: int = r.host.world.tick
	for i in 100:
		r.hub.step()
		r.host.poll()
		r.host.try_step()
	assert_true(r.host.world.tick <= t0 + r.host.input_delay + 1)
	assert_eq(r.host.waiting_for(), [1] as Array[int])

func test_more_than_frame_cap_commands_do_not_stall() -> void:
	# Regression #141: 40 Commands in einem Tick duerfen den Empfaenger nicht dauerhaft blockieren.
	var r := _rig()
	_started(r)
	_play(r, 10)
	for i in 40:
		r.client.submit_local(SellCommand.make(0, 0, 0, Vector2i(5, 5)))
	for i in 3:
		r.host.submit_local(SellCommand.make(0, 0, 0, Vector2i(5, 5)))
	_play(r, 60)
	assert_eq(r.host.world.tick, 60, "Host darf nicht haengen")
	assert_eq(r.client.world.tick, 60)
	assert_eq(r.host.world.state_hash(), r.client.world.state_hash())
	assert_eq(r.host.dropped_messages, 0)
	assert_eq(r.client.dropped_messages, 0)
	assert_true(r.fails.is_empty(), str(r.fails))

func test_local_queue_is_bounded() -> void:
	var r := _rig()
	_started(r)
	for i in LockstepSession.MAX_QUEUE + 50:
		r.client.submit_local(SellCommand.make(0, 0, 0, Vector2i(5, 5)))
	assert_eq(r.client.rejected_local, 50)
	_play(r, 80)   # 512 Commands brauchen 16 Ticks Abfluss
	assert_eq(r.host.world.tick, 80)
	assert_eq(r.host.world.state_hash(), r.client.world.state_hash())

# --- Start-Handshake: Client prueft gegen eigene Daten und validiert die Regeln (#143) ---

func _start_msg(rules: Dictionary, shop: Dictionary) -> Dictionary:
	return {"k": "start", "info": {"seed": 1, "rules": rules, "shop": shop, "delay": 4, "players": [0, 1], "mode": "maul", "factions": ["elves", "elves"],
		"content": ModeRegistry.default_mode().content_hash(rules, shop)}}

func test_client_rejects_start_with_foreign_content() -> void:
	# selbstkonsistent (Hash passt zu den mitgeschickten Daten), aber nicht zu den Daten des Clients
	var r := _rig()
	_pump(r)
	var rules := _rules.duplicate(true)
	rules["start_gold"] += 1
	_raw(r.th, _start_msg(rules, _shop))
	_pump(r)
	assert_eq(r.client.phase, LockstepSession.Phase.FAILED)
	assert_eq(r.fails.size(), 1, str(r.fails))

func test_client_rejects_incomplete_or_absurd_rules() -> void:
	var broken := []
	var a := _rules.duplicate(true)
	a["wave"].erase("hp0")
	broken.append(a)
	var b := _rules.duplicate(true)
	b["enemy_types"][0]["count"] = 1 << 40   # haengt die Spawn-Schleife
	broken.append(b)
	var c := _rules.duplicate(true)
	c["enemy_types"] = []
	broken.append(c)
	for rules in broken:
		var r := _rig()
		# Client mit dem Hash der kaputten Daten: Hash-Pruefung allein wuerde durchgehen
		r.client._content = ModeRegistry.default_mode().content_hash(rules, _shop)
		_pump(r)
		_raw(r.th, _start_msg(rules, _shop))
		_pump(r)
		assert_eq(r.client.phase, LockstepSession.Phase.FAILED)
		assert_eq(r.fails.size(), 1, str(r.fails))
		assert_true(r.client.world == null, "keine Welt gebaut")

func test_host_start_refuses_invalid_data() -> void:
	var r := _rig()
	_pump(r)
	var rules := _rules.duplicate(true)
	rules["wave"].erase("hp0")
	assert_true(not r.host.host_start(1, rules, _shop, 4))
	assert_eq(r.host.phase, LockstepSession.Phase.FAILED)
	assert_true(r.host.fail_text.contains("hp0"), r.host.fail_text)

func test_data_error_shape_checks() -> void:
	assert_eq(SimWorld.data_error(_rules, _shop), "")
	var s := _shop.duplicate(true)
	s["single"].erase("damage")
	assert_ne(SimWorld.data_error(_rules, s), "")
	s = _shop.duplicate(true)
	s["area"]["mode"] = "bogus"
	assert_ne(SimWorld.data_error(_rules, s), "")
