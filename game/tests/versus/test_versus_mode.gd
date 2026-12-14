extends "res://tests/test_case.gd"
## Versus-Modus (ADR-0025): Daten, Bots (Solo und Lobby), Lockstep-Handshake mit Bots, Snapshot mit Bot-Zustand.

var _mode: GameMode = ModeRegistry.get_mode("versus")
var _rules: Dictionary = _mode.load_rules()
var _shop: Dictionary = _mode.load_shop()

func _bot_world(seed_value := 5, bots := 2) -> VersusWorld:
	var w := VersusWorld.new(seed_value)
	assert_true(w.setup(_rules.duplicate(true), _shop), w.data_err)
	var everyone: Array = [0]
	var bl: Array = []
	for i in bots:
		everyone.append(i + 1)
		bl.append(i + 1)
	w.set_roster(everyone)
	w.set_bots(bl)
	return w

func test_mode_data_valid_and_distinct_from_maul() -> void:
	assert_true(_mode != null and _mode.supports_bots())
	assert_eq(_mode.data_error(_rules, _shop), "")
	var maul := ModeRegistry.get_mode("maul")
	assert_true(_mode.content_hash(_rules, _shop) != maul.content_hash(maul.load_rules(), maul.load_shop()))
	assert_true(_rules.has("relics"), "V4: Relikte je Board")
	assert_eq(_rules["lives"], 20)

func test_bots_play_and_build_on_own_boards() -> void:
	var w := _bot_world()
	w.run(400)
	assert_true(w.is_bot(1) and w.is_bot(2) and not w.is_bot(0))
	assert_true(w.board_of(1).buildings.size() > 0, "Bot 1 baut")
	assert_true(w.board_of(2).buildings.size() > 0, "Bot 2 baut")
	assert_eq(w.board_of(0).buildings.size(), 0, "Menschenboard bleibt leer")

func test_bots_are_deterministic_and_snapshot_keeps_their_state() -> void:
	var a := _bot_world()
	var b := _bot_world()
	a.run(300)
	b.run(300)
	assert_eq(a.state_hash(), b.state_hash())
	var c := VersusWorld.from_dict(a.to_dict(), _rules.duplicate(true), _shop)
	assert_true(c != null)
	assert_eq(c.state_hash(), a.state_hash())
	a.run(300)
	c.run(300)
	assert_eq(c.state_hash(), a.state_hash(), "nach Resync entscheiden die Bots identisch")

func test_solo_runner_starts_versus_with_bots() -> void:
	var r := LevelRunner.new()
	r.mode = _mode
	assert_true(r.start(3, {}, "", 2))
	var w := r.sim as VersusWorld
	assert_true(w != null)
	assert_eq(w.players, [0, 1, 2] as Array[int])
	assert_eq(w.bots, [1, 2] as Array[int])
	assert_true(r.start(3, {}, "elves", 0))
	assert_eq((r.sim as VersusWorld).bots.size(), 0)
	r.free()

func _rig(content: int) -> Array:
	var hub := LoopbackHub.new(5)
	var th := hub.create_host()
	var tc := hub.create_client()
	return [hub, LockstepSession.new(th, content, _mode), LockstepSession.new(tc, content, _mode)]

func _pump(hub: LoopbackHub, host: LockstepSession, client: LockstepSession, n := 10) -> void:
	for i in n:
		hub.step()
		host.poll()
		client.poll()

func test_lobby_bots_reach_the_start_info_and_the_world() -> void:
	var content := _mode.content_hash(_rules, _shop)
	var rig := _rig(content)
	var hub: LoopbackHub = rig[0]
	var host: LockstepSession = rig[1]
	var client: LockstepSession = rig[2]
	_pump(hub, host, client)
	assert_eq(host.set_bot_count(5), 2, "2 Mitspieler + 2 Bots = Maximum 4")
	_pump(hub, host, client)
	assert_eq(client.bot_count, 2, "Client sieht die Bots")
	var infos: Array = []
	for s in [host, client]:
		var ss: LockstepSession = s
		ss.started.connect(func(info: Dictionary): infos.append(info); ss.attach_world(LockstepSession.build_world(info, _mode)))
	assert_true(host.host_start(9, _rules.duplicate(true), _shop, 4))
	_pump(hub, host, client)
	assert_eq(infos.size(), 2)
	for info in infos:
		assert_eq(info["bots"], [2, 3])
		assert_eq(info["factions"].size(), 4)
	var hw := host.world as VersusWorld
	assert_eq(hw.players, [0, 1, 2, 3] as Array[int])
	assert_eq(hw.bots, [2, 3] as Array[int])
	for i in 200:
		hub.step()
		host.poll()
		client.poll()
		for s in [host, client]:
			var ss: LockstepSession = s
			if ss.world.tick < 120:
				ss.try_step()
	assert_eq(host.world.tick, 120)
	assert_eq(host.world.state_hash(), client.world.state_hash())

func test_bots_rejected_for_modes_without_bots() -> void:
	var maul := ModeRegistry.get_mode("maul")
	var rig := [LoopbackHub.new(5)]
	var hub: LoopbackHub = rig[0]
	var host := LockstepSession.new(hub.create_host(), 1, maul)
	assert_eq(host.set_bot_count(2), 0)

func test_bot_levels_valid_and_rejected_when_broken() -> void:
	assert_eq(VersusWorld.data_error(_rules, _shop), "")
	var r := _rules.duplicate(true)
	r["versus"]["bot_level"] = "gibtsnicht"
	assert_true(VersusWorld.data_error(r, _shop) != "")
	r = _rules.duplicate(true)
	r["versus"]["bot_levels"]["easy"]["unbekannt"] = 3
	assert_true(VersusWorld.data_error(r, _shop) != "")
	r = _rules.duplicate(true)
	r["versus"]["bot_levels"]["easy"]["decide_every"] = 0
	assert_true(VersusWorld.data_error(r, _shop) != "")

func test_bot_levels_differ_and_survive_snapshot() -> void:
	var w := _bot_world()
	assert_true(w.set_bot_level(1, "hard"))
	assert_true(w.set_bot_level(2, "easy"))
	assert_true(not w.set_bot_level(0, "hard"), "Mensch ist kein Bot")
	assert_true(not w.set_bot_level(1, "nope"))
	assert_true(w.bot_every(1) < w.bot_every(2))
	var same := _bot_world()
	assert_true(w.state_hash() != same.state_hash(), "Stufe steht im Hash")
	w.run(500)
	assert_true(w.board_of(1).buildings.size() > w.board_of(2).buildings.size(), "schwerer Bot baut mehr als leichter")
	var c := VersusWorld.from_dict(w.to_dict(), _rules.duplicate(true), _shop)
	assert_true(c != null)
	assert_eq(c.bot_level_of(1), "hard")
	assert_eq(c.bot_level_of(2), "easy")
	assert_eq(c.state_hash(), w.state_hash())
	w.run(300)
	c.run(300)
	assert_eq(c.state_hash(), w.state_hash())

# --- Bot-Stufe waehlbar (Menue/Lobby) ---
func test_mode_bot_level_options_and_validation() -> void:
	assert_eq(_mode.bot_level_options(_rules), ["easy", "normal", "hard"] as Array[String])
	assert_eq(_mode.bot_level_default(_rules), "normal")
	assert_true(_mode.bot_level_valid(_rules, "hard"))
	assert_true(not _mode.bot_level_valid(_rules, "nope") and not _mode.bot_level_valid(_rules, 3))
	var maul := ModeRegistry.get_mode("maul")
	assert_true(maul.bot_level_options(maul.load_rules()).is_empty())

func test_solo_runner_applies_bot_level() -> void:
	var r := LevelRunner.new()
	r.mode = _mode
	assert_true(r.start(3, {}, "", 2, "hard"))
	var w := r.sim as VersusWorld
	assert_eq(w.bot_level_of(1), "hard")
	assert_eq(w.bot_level_of(2), "hard")
	assert_true(r.start(3, {}, "", 2))
	assert_eq((r.sim as VersusWorld).bot_level_of(1), "normal")
	assert_true(r.start(3, {}, "", 2, "nope"))   # ungueltig => Standard
	assert_eq((r.sim as VersusWorld).bot_level_of(1), "normal")
	r.free()

func test_lobby_bot_level_reaches_all_worlds() -> void:
	var rig := _rig(_mode.content_hash(_rules, _shop))
	var hub: LoopbackHub = rig[0]
	var host: LockstepSession = rig[1]
	var client: LockstepSession = rig[2]
	_pump(hub, host, client)
	host.set_bot_count(2)
	assert_eq(host.set_bot_level("nope"), "", "ungueltige Stufe ignoriert")
	assert_eq(host.set_bot_level("easy"), "easy")
	_pump(hub, host, client)
	assert_eq(client.bot_level, "easy", "Client spiegelt die Stufe")
	assert_eq(client.set_bot_level("hard"), "easy", "nur der Host waehlt")
	var infos: Array = []
	for s in [host, client]:
		var ss: LockstepSession = s
		ss.started.connect(func(info: Dictionary): infos.append(info); ss.attach_world(LockstepSession.build_world(info, _mode)))
	assert_true(host.host_start(9, _rules.duplicate(true), _shop, 4))
	_pump(hub, host, client)
	assert_eq(infos.size(), 2)
	for info in infos:
		assert_eq(info["bot_level"], "easy")
	var hw := host.world as VersusWorld
	var cw := client.world as VersusWorld
	assert_eq(hw.bot_level_of(2), "easy")
	assert_eq(cw.bot_level_of(3), "easy")
	assert_eq(hw.state_hash(), cw.state_hash())

func test_start_info_rejects_unknown_bot_level() -> void:
	var info := {"rules": _rules, "players": [0], "bots": [1], "factions": ["elves", "elves"], "bot_level": "godlike"}
	assert_eq(_mode.start_info_error(info), "bot_level: unbekannte Stufe")
	info["bot_level"] = "hard"
	assert_eq(_mode.start_info_error(info), "")
