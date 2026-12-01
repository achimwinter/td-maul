extends "res://tests/test_case.gd"
## Fraktionswahl im Koop (Paket E, ADR-0020): Lobby-Nachrichten, Start-Handshake, Validierung, Solo-Start, Prefs.

var _maul := ModeRegistry.get_mode("maul")
var _rules: Dictionary = _maul.load_rules()
var _shop: Dictionary = _maul.load_shop()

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
	var content := _maul.content_hash(_rules, _shop)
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

func _raw(t: Transport, msg: Dictionary) -> void:
	t.send(1 if not t.is_host() else 2, Wire.encode(msg))

func _play(r: Rig, ticks: int) -> void:
	for i in ticks * 4:
		r.hub.step()
		r.host.poll()
		r.client.poll()
		for s in [r.host, r.client]:
			var ss: LockstepSession = s
			if ss.world.tick < ticks:
				ss.try_step()
		if r.host.world.tick >= ticks and r.client.world.tick >= ticks:
			return

func test_both_players_choose_and_see_each_other() -> void:
	var r := _rig()
	_pump(r)
	assert_true(r.host.set_faction("orcs"))
	assert_true(r.client.set_faction("undead"))
	_pump(r)
	assert_eq(r.host.factions, {0: "orcs", 1: "undead"})
	assert_eq(r.client.factions, {0: "orcs", 1: "undead"}, "Client spiegelt die Wahl des Hosts")

func test_client_choice_before_welcome_arrives_after_join() -> void:
	var r := _rig()
	assert_true(r.client.set_faction("humans"), "vor dem Welcome erlaubt")
	_pump(r)
	assert_eq(r.host.factions.get(1), "humans")

func test_start_carries_factions_and_world_uses_them() -> void:
	var r := _rig()
	_pump(r)
	r.host.set_faction("elves")
	r.client.set_faction("undead")
	_pump(r)
	r.host.host_start(7, _rules.duplicate(true), _shop, 4)
	_pump(r)
	for s in [r.host, r.client]:
		var w := (s as LockstepSession).world as SimWorld
		assert_true(w != null)
		assert_eq(w.faction_of(0), "elves")
		assert_eq(w.faction_of(1), "undead")
		for c in w.shop_items(0).slice(0, 4):
			assert_true(SimWorld.pool_in(w.rules, "elves").has(c))
		for c in w.shop_items(1).slice(0, 4):
			assert_true(SimWorld.pool_in(w.rules, "undead").has(c))
	assert_eq(r.host.world.state_hash(), r.client.world.state_hash())
	_play(r, 400)
	assert_eq(r.host.world.state_hash(), r.client.world.state_hash(), "gleicher Zustand nach 400 Ticks")
	assert_eq(r.fails.size(), 0, str(r.fails))

func test_default_faction_without_choice() -> void:
	var r := _rig()
	_pump(r)
	r.host.host_start(7, _rules.duplicate(true), _shop, 4)
	_pump(r)
	var w := r.client.world as SimWorld
	assert_eq(w.faction_of(0), "elves")
	assert_eq(w.faction_of(1), "elves")

func test_different_choices_give_different_worlds() -> void:
	var hashes := []
	for pair in [["elves", "elves"], ["elves", "orcs"], ["orcs", "elves"]]:
		var r := _rig()
		_pump(r)
		r.host.set_faction(pair[0])
		r.client.set_faction(pair[1])
		_pump(r)
		r.host.host_start(7, _rules.duplicate(true), _shop, 4)
		_pump(r)
		hashes.append(r.host.world.state_hash())
	assert_ne(hashes[0], hashes[1])
	assert_ne(hashes[1], hashes[2])

func test_invalid_faction_rejected_locally() -> void:
	var r := _rig()
	_pump(r)
	assert_true(not r.host.set_faction("dwarves"))
	assert_true(not r.host.set_faction(""))
	assert_true(not r.client.set_faction("Elves"))
	assert_true(r.host.factions.is_empty())

func test_invalid_faction_message_from_client_is_dropped() -> void:
	var r := _rig()
	_pump(r)
	r.host.set_faction("humans")
	_pump(r)
	var dropped := r.host.dropped_messages
	for bad in ["dwarves", 5, null, ["elves"], {"x": 1}, "", "ELVES"]:
		_raw(r.tc, {"k": "faction", "f": bad})
	_raw(r.tc, {"k": "faction"})
	_pump(r)
	assert_eq(r.host.factions, {0: "humans"}, "nichts uebernommen")
	assert_true(r.host.dropped_messages >= dropped + 7)
	assert_eq(r.fails.size(), 0, "ungueltige Wahl ist kein Sitzungsabbruch")
	_raw(r.tc, {"k": "faction", "f": "orcs"})
	_pump(r)
	assert_eq(r.host.factions.get(1), "orcs", "danach funktioniert die Wahl weiter")

func test_faction_message_cannot_be_forged_for_other_player() -> void:
	var r := _rig()
	_pump(r)
	_raw(r.tc, {"k": "faction", "f": "orcs", "p": 0})   # Absender zaehlt, nicht das Feld p
	_pump(r)
	assert_eq(r.host.factions, {1: "orcs"})

func test_host_only_message_from_client_dropped() -> void:
	var r := _rig()
	_pump(r)
	var dropped := r.host.dropped_messages
	_raw(r.tc, {"k": "factions", "f": [[0, "orcs"]]})
	_pump(r)
	assert_true(r.host.factions.is_empty())
	assert_eq(r.host.dropped_messages, dropped + 1)

func test_malformed_factions_from_host_ignored_by_client() -> void:
	var r := _rig()
	_pump(r)
	r.host.set_faction("elves")
	_pump(r)
	assert_eq(r.client.factions, {0: "elves"})
	for bad in [[[0, "dwarves"]], [[0]], [["0", "elves"]], "x", [[9, "elves"]], [[0, "orcs"], [1]]]:
		_raw(r.th, {"k": "factions", "f": bad})
	_pump(r)
	assert_eq(r.client.factions, {0: "elves"}, "ungueltige Listen werden komplett verworfen")
	assert_eq(r.fails.size(), 0)

func test_choice_ignored_after_start() -> void:
	var r := _rig()
	_pump(r)
	r.host.host_start(7, _rules.duplicate(true), _shop, 4)
	_pump(r)
	assert_true(not r.host.set_faction("orcs"))
	assert_true(not r.client.set_faction("orcs"))
	_raw(r.tc, {"k": "faction", "f": "orcs"})
	_pump(r)
	assert_eq((r.host.world as SimWorld).faction_of(1), "elves")

func test_client_rejects_invalid_start_factions() -> void:
	var good := ["elves", "orcs"]
	var cases := {
		"unbekannt": ["elves", "dwarves"],
		"zu kurz": ["elves"],
		"zu lang": ["elves", "orcs", "humans"],
		"typ": ["elves", 3],
		"leer": [],
		"leerer name": ["elves", ""],
	}
	for k in cases:
		var r := _rig()
		_pump(r)
		var info := _info(cases[k])
		_raw(r.th, {"k": "start", "info": info})
		_pump(r)
		assert_eq(r.client.phase, LockstepSession.Phase.FAILED, "Client muss ablehnen: " + k)
	var r2 := _rig()
	_pump(r2)
	_raw(r2.th, {"k": "start", "info": _info(good)})
	_pump(r2)
	assert_eq(r2.client.phase, LockstepSession.Phase.RUNNING, "gueltiger Start wird angenommen")
	var r3 := _rig()
	_pump(r3)
	var info := _info(good)
	info.erase("factions")
	_raw(r3.th, {"k": "start", "info": info})
	_pump(r3)
	assert_eq(r3.client.phase, LockstepSession.Phase.FAILED, "fehlende Fraktionen bei Fraktionsdaten")

func _info(facs: Variant) -> Dictionary:
	return {"seed": 1, "rules": _rules, "shop": _shop, "delay": 4, "players": [0, 1], "mode": "maul",
		"factions": facs, "content": _maul.content_hash(_rules, _shop)}

func test_build_world_rejects_invalid_factions() -> void:
	assert_true(LockstepSession.build_world(_info(["elves", "orcs"])) != null)
	assert_true(LockstepSession.build_world(_info(["elves", "dwarves"])) == null)
	assert_true(LockstepSession.build_world(_info(["elves"])) == null)
	var w := LockstepSession.build_world(_info(["humans", "undead"]), _maul) as SimWorld
	assert_eq(w.faction_of(0), "humans")
	assert_eq(w.faction_of(1), "undead")

func test_mode_resolve_factions() -> void:
	assert_eq(_maul.resolve_factions([0, 2], {0: "orcs"}, _rules), ["orcs", "elves"], "fehlend: Standardfraktion")
	assert_eq(_maul.resolve_factions([0, 1], {0: "x", 1: 4}, _rules), ["elves", "elves"], "ungueltig: Standardfraktion")
	assert_eq(_maul.resolve_factions([0], {}, {}), [], "ohne Fraktionsdaten leer")
	var opts: Array[Dictionary] = _maul.faction_options(_rules)
	assert_eq(opts.map(func(o): return o["id"]), ["elves", "humans", "orcs", "undead"])
	assert_eq(ModeRegistry.get_mode("rogue").faction_options({}), [])

func test_solo_runner_start_with_faction() -> void:
	for f in ["elves", "humans", "orcs", "undead"]:
		var r := LevelRunner.new()
		assert_true(r.start(5, {}, f))
		var w := r.sim as SimWorld
		assert_eq(w.faction_of(0), f)
		for c in w.shop_items(0).slice(0, 4):
			assert_true(SimWorld.pool_in(w.rules, f).has(c), f)
		r.free()
	var r2 := LevelRunner.new()
	assert_true(r2.start(5, {}, "dwarves"), "ungueltige Wahl faellt auf die Standardfraktion")
	assert_eq((r2.sim as SimWorld).faction_of(0), "elves")
	r2.free()
	var r3 := LevelRunner.new()
	assert_true(r3.start(5))
	assert_eq((r3.sim as SimWorld).faction_of(0), "elves", "ohne Wahl: Standardfraktion")
	r3.free()

func test_solo_same_seed_same_faction_deterministic() -> void:
	var hs := []
	for i in 2:
		var r := LevelRunner.new()
		r.start(9, {}, "orcs")
		for k in 300:
			r.sim.step()
		hs.append(r.sim.state_hash())
		r.free()
	assert_eq(hs[0], hs[1])

func test_faction_pref_roundtrip() -> void:
	var old_path := UiPrefs.path
	var old_fmt := UiPrefs.mode_path_fmt
	var old_mode := UiPrefs.mode_id
	UiPrefs.path = "user://test_fac_ui_prefs.cfg"
	UiPrefs.mode_path_fmt = "user://test_fac_%s_prefs.cfg"
	UiPrefs.mode_id = "maul"
	DirAccess.remove_absolute(UiPrefs.path)
	DirAccess.remove_absolute(UiPrefs.mode_path())
	UiPrefs.load_prefs()
	assert_eq(UiPrefs.get_value("faction"), "")
	UiPrefs.set_value("faction", "undead")
	UiPrefs.load_prefs()
	assert_eq(UiPrefs.get_value("faction"), "undead")
	DirAccess.remove_absolute(UiPrefs.path)
	DirAccess.remove_absolute(UiPrefs.mode_path())
	UiPrefs.path = old_path
	UiPrefs.mode_path_fmt = old_fmt
	UiPrefs.mode_id = old_mode
	UiPrefs.load_prefs()
