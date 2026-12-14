extends "res://tests/test_case.gd"
## Zwei Modi in einem Projekt (ADR-0019, PR 5): Registrierung, Isolation der Command-Registry,
## Content-Hash je Modus, Determinismus beider Sims ueber den GameMode-Weg, Handshake Rogue.

func test_both_modes_registered() -> void:
	assert_eq(ModeRegistry.ids(), ["maul", "versus", "rogue", "hero_lines"] as Array[String])
	assert_true(ModeRegistry.get_mode("rogue") is RogueMode)
	assert_eq(ModeRegistry.default_mode().id, "maul")

func test_command_registries_are_isolated_per_mode() -> void:
	var maul := ModeRegistry.get_mode("maul")
	var rogue := ModeRegistry.get_mode("rogue")
	assert_eq(rogue.command_type_names(), ["buy", "choose_levelup", "upgrade"] as Array[String])
	rogue.register_commands()
	assert_true(Command.from_dict(maul_build()) == null, "Rogue kennt build nicht")
	assert_eq(Wire.decode_commands([maul_build()], 1, 5).size(), 0, "Wire: Maul-Command im Rogue-Spiel verworfen")
	assert_eq(Wire.decode_commands([{"t": "buy", "s": 1, "i": "single", "cx": 3, "cy": 4}], 1, 5).size(), 1)
	maul.register_commands()
	assert_eq(Wire.decode_commands([{"t": "buy", "s": 1, "i": "single", "cx": 3, "cy": 4}], 1, 5).size(), 0, "Maul kennt buy nicht")
	assert_eq(Wire.decode_commands([maul_build()], 1, 5).size(), 1)

func maul_build() -> Dictionary:
	return {"t": "build", "s": 1, "i": "stone", "cx": 3, "cy": 4}

func test_content_hash_differs_between_modes() -> void:
	var a := ModeRegistry.get_mode("maul")
	var b := ModeRegistry.get_mode("rogue")
	var same_rules := {"x": 1}
	assert_ne(a.content_hash(same_rules, {}), b.content_hash(same_rules, {}), "gleiche Daten, anderer Modus")
	assert_ne(b.content_hash(b.load_rules(), b.load_shop()), a.content_hash(a.load_rules(), a.load_shop()))

func test_each_mode_loads_valid_data_and_world() -> void:
	for id in ModeRegistry.ids():
		var m := ModeRegistry.get_mode(id)
		var rules := m.load_rules()
		var shop := m.load_shop()
		assert_eq(m.data_error(rules, shop), "", "%s: Daten gueltig" % id)
		for k in m.rules_required_keys():
			assert_true(rules.has(k), "%s: Regel %s fehlt" % [id, k])
		var w := m.create_world(7)
		assert_true(w.setup(rules.duplicate(true), shop), "%s: setup" % id)

func test_world_determinism_through_mode_interface() -> void:
	## Je Modus: gleicher Seed, gleiche Ticks => gleicher State-Hash; anderer Seed => anderer Hash.
	for id in ModeRegistry.ids():
		var m := ModeRegistry.get_mode(id)
		var hashes := []
		for seed_v in [11, 11, 12]:
			var w := m.create_world(seed_v)
			assert_true(w.setup(m.load_rules(), m.load_shop()))
			w.set_roster([0])
			for i in 300:
				w.step()
			hashes.append(w.state_hash())
		assert_eq(hashes[0], hashes[1], "%s: deterministisch" % id)
		assert_ne(hashes[0], hashes[2], "%s: Seed wirkt" % id)

func test_world_roundtrip_through_snapshot_per_mode() -> void:
	for id in ModeRegistry.ids():
		var m := ModeRegistry.get_mode(id)
		var rules := m.load_rules()
		var shop := m.load_shop()
		var w := m.create_world(5)
		assert_true(w.setup(rules.duplicate(true), shop))
		w.set_roster([0])
		for i in 200:
			w.step()
		var back := m.world_from_dict(w.to_dict(), rules.duplicate(true), shop)
		assert_true(back != null, "%s: Snapshot" % id)
		if back != null:
			assert_eq(back.state_hash(), w.state_hash(), "%s: Snapshot-Hash" % id)

func test_rogue_handshake_rejects_maul_peer() -> void:
	var rogue := ModeRegistry.get_mode("rogue")
	var maul := ModeRegistry.get_mode("maul")
	var hub := LoopbackHub.new(1)
	var th := hub.create_host()
	var tc := hub.create_client()
	var rules := rogue.load_rules()
	var shop := rogue.load_shop()
	var sh := LockstepSession.new(th, rogue.content_hash(rules, shop), rogue)
	var sc := LockstepSession.new(tc, maul.content_hash(rules, shop), maul)
	for i in 20:
		hub.step()
		sh.poll()
		sc.poll()
	assert_true(sc.phase == LockstepSession.Phase.FAILED or sc.fail_code == "mode" or sh.players.size() == 1, "kein Beitritt")
	assert_eq(sh.players.size(), 1)
