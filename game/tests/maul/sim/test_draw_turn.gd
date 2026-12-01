extends "res://tests/test_case.gd"
## Zug-Mechanik (ADR-0018): Hand ziehen, platzieren, genau einen behalten (Rest wird Stein), Kombinieren, Turmtypen.

## Welt mit endloser Bauphase; die Hand eines Spielers wird fest vorgegeben (die Ziehung selbst testen andere Tests).
func _world(hand0: Array = [], seed_value := 1) -> SimWorld:
	var w := MazeUtil.world(seed_value)
	if not hand0.is_empty():
		w.hands[0] = hand0.duplicate()
	return w

func _cmd(w: SimWorld, c: Command) -> void:
	c.tick = w.tick
	w.submit(c)
	w.step()

func _place(w: SimWorld, item: String, cell: Vector2i, player := 0) -> void:
	_cmd(w, BuildCommand.make(player, 0, w.tick * 10 + 1, item, cell))

func test_hands_dealt_per_player_from_pool() -> void:
	var w := MazeUtil.world(7)
	var pool: Array = w.rules["draw"]["pool"]
	for p in w.golds.size():
		assert_eq(w.hands[p].size(), 5)
		for it in w.hands[p]:
			assert_true(pool.has(it), it)
			assert_eq(w.shop_defs[it]["tier"], 1)
		assert_eq(w.drawn[p], [])
	assert_eq(MazeUtil.world(7).hands, w.hands, "gleicher Seed => gleiche Haende")
	assert_ne(MazeUtil.world(8).hands, w.hands)
	assert_ne(w.hands[0], w.hands[1], "je Spieler eigener Stream")

func test_hand_deal_independent_of_other_players_and_streams() -> void:
	var r2 := MazeUtil.rules()
	r2["players"] = 2
	var a := SimWorld.new(5)
	a.setup(r2, MazeUtil.shop())
	var b := MazeUtil.default_world(5)
	assert_eq(a.hands[0], b.hands[0])
	assert_eq(a.hands[1], b.hands[1], "Spieler 1 unabhaengig von der Spielerzahl")
	var c := SimWorld.new(5)
	c.rng.next_u32("waves")   # fremder Stream verbraucht
	c.setup(MazeUtil.rules(), MazeUtil.shop())
	assert_eq(c.hands[0], b.hands[0])

func test_place_from_hand_is_free_and_consumes_card() -> void:
	var w := _world(["single", "area", "slow", "poison", "single"])
	var gold := w.gold_of(0)
	_place(w, "area", Vector2i(20, 20))
	var b := w.building_at(Vector2i(20, 20))
	assert_true(b != null and b.def_id == "area")
	assert_eq(w.gold_of(0), gold, "Handkarten kosten kein Gold")
	assert_eq(b.paid, 0)
	assert_eq(w.hands[0], ["single", "slow", "poison", "single"], "genau eine Karte verbraucht")
	assert_eq(w.drawn[0], [b.id])
	assert_true(w.map.is_solid(Vector2i(20, 20)))
	assert_eq(w.golds[1], gold, "andere Spieler unberuehrt")

func test_build_command_needs_card_or_buyable() -> void:
	var w := _world(["single", "single", "single", "single", "single"])
	_place(w, "area", Vector2i(20, 20))   # nicht in der Hand, nicht kaufbar
	assert_true(w.building_at(Vector2i(20, 20)) == null)
	assert_eq(w.events[0]["reason"], "nohand")
	assert_eq(w.preview_build(0, "area", Vector2i(20, 20), true), "nohand")
	assert_eq(w.preview_build(0, "single", Vector2i(20, 20), true), "")
	assert_eq(w.preview_build(0, "stone", Vector2i(20, 20), true), "")
	assert_eq(w.preview_build(1, "single", Vector2i(20, 20), true), "nohand", "Karte gehoert Spieler 0")
	_place(w, "stone", Vector2i(21, 20))   # Stein: kaufbar
	assert_true(w.building_at(Vector2i(21, 20)).def_id == "stone")

func test_stone_costs_gold_and_refunds_half() -> void:
	var w := _world()
	var g := w.gold_of(0)
	_place(w, "stone", Vector2i(20, 20))
	assert_eq(w.gold_of(0), g - 10)
	_cmd(w, SellCommand.make(0, 0, 77, Vector2i(20, 20)))
	assert_eq(w.gold_of(0), g - 5, "50 % Teilerstattung")
	assert_true(w.building_at(Vector2i(20, 20)) == null)

func test_hand_stones_sell_for_zero_gold_no_farm() -> void:
	var w := _world(["single", "area", "slow", "poison", "single"])
	var cells: Array[Vector2i] = [Vector2i(20, 20), Vector2i(21, 20), Vector2i(22, 20), Vector2i(23, 20)]
	var items := ["single", "area", "slow", "poison"]
	for i in 4:
		_place(w, items[i], cells[i])
	_cmd(w, KeepCommand.make(0, 0, 78, cells[0]))
	var gold := w.gold_of(0)
	for i in [1, 2, 3]:
		_cmd(w, SellCommand.make(0, 0, 80 + i, cells[i]))
		assert_true(w.building_at(cells[i]) == null, "Stein verkauft")
	assert_eq(w.gold_of(0), gold, "Hand-Steine bringen 0 Gold")

func test_keep_one_turns_rest_into_stones() -> void:
	var w := _world(["single", "area", "slow", "poison", "single"])
	var cells: Array[Vector2i] = [Vector2i(20, 20), Vector2i(21, 20), Vector2i(22, 20), Vector2i(23, 20)]
	var items := ["single", "area", "slow", "poison"]
	for i in 4:
		_place(w, items[i], cells[i])
	var gold := w.gold_of(0)
	var len_before := w.map.path_length()
	_cmd(w, KeepCommand.make(0, 0, 78, cells[2]))
	assert_eq(w.building_at(cells[2]).def_id, "slow", "behalten")
	for i in [0, 1, 3]:
		var b := w.building_at(cells[i])
		assert_eq(b.def_id, "stone", "Rest wird Stein")
		assert_eq(b.paid, 0, "Hand-Stein ist geschenkt (keine Erstattung)")
		assert_true(w.map.is_solid(cells[i]), "Wegblocker bleibt")
		assert_eq(b.owner_id, 0)
	assert_eq(w.drawn[0], [])
	assert_eq(w.hands[0], [], "uebrige Handkarte verfaellt")
	assert_eq(w.gold_of(0), gold)
	assert_eq(w.map.path_length(), len_before, "Steine aendern das Maze nicht")
	assert_true(w.map.path_exists())
	var kinds := w.events.map(func(e): return e["type"])
	assert_eq(kinds.count("tower_stoned"), 3)
	assert_true("tower_kept" in kinds)
	# Hand-Stein verkaufen: keine Erstattung (Gold-Farm-Schutz)
	_cmd(w, SellCommand.make(0, 0, 79, cells[0]))
	assert_eq(w.gold_of(0), gold)

func test_keep_rejections() -> void:
	var w := _world(["single", "area", "slow", "poison", "single"])
	_place(w, "single", Vector2i(20, 20))
	_place(w, "stone", Vector2i(30, 30))   # gekaufter Stein: nicht Teil der Ziehung
	_cmd(w, KeepCommand.make(0, 0, 80, Vector2i(30, 30)))
	assert_eq(w.events[0]["type"], "keep_rejected")
	_cmd(w, KeepCommand.make(1, 0, 81, Vector2i(20, 20)))   # fremder Spieler
	assert_eq(w.events[0]["type"], "keep_rejected")
	_cmd(w, KeepCommand.make(0, 0, 82, Vector2i(25, 25)))   # leere Kachel
	assert_eq(w.events[0]["type"], "keep_rejected")
	assert_eq(w.drawn[0].size(), 1, "nichts entschieden")
	_cmd(w, KeepCommand.make(0, 0, 83, Vector2i(20, 20)))
	assert_eq(w.events[0]["type"], "tower_kept")
	_cmd(w, KeepCommand.make(0, 0, 84, Vector2i(20, 20)))   # schon entschieden
	assert_eq(w.events[0]["type"], "keep_rejected")

func test_keep_with_single_placed_card_discards_rest_of_hand() -> void:
	var w := _world(["single", "area", "slow", "poison", "single"])
	_place(w, "single", Vector2i(20, 20))
	_cmd(w, KeepCommand.make(0, 0, 80, Vector2i(20, 20)))
	assert_eq(w.building_at(Vector2i(20, 20)).def_id, "single")
	assert_eq(w.hands[0], [])
	_place(w, "area", Vector2i(21, 20))
	assert_true(w.building_at(Vector2i(21, 20)) == null, "Karten verfallen nach dem Behalten")

func test_pending_draw_auto_resolved_at_wave_start_and_new_hand_after_wave() -> void:
	var w := MazeUtil.default_world(3)
	w.hands[0] = ["area", "single", "slow", "poison", "single"]
	_place(w, "slow", Vector2i(20, 20))
	_place(w, "single", Vector2i(21, 20))
	assert_eq(w.drawn[0].size(), 2)
	for p in w.roster:
		w.try_ready(p, true)
	w.step()
	assert_true(not w.director.in_build_phase())
	assert_eq(w.building_at(Vector2i(20, 20)).def_id, "slow", "erster platzierter bleibt")
	assert_eq(w.building_at(Vector2i(21, 20)).def_id, "stone")
	assert_eq(w.hands[0], [])
	assert_eq(w.drawn[0], [])
	# Welle abarbeiten -> neue Bauphase -> neue Hand
	var old_hands := w.hands.duplicate(true)
	var guard := 0
	while not w.director.in_build_phase() and guard < 100000 and not w.is_over():
		guard += 1
		for e in w.enemies:
			e.take_damage(w, 1 << 30, 0)
		w.step()
	assert_true(w.director.in_build_phase())
	for p in w.golds.size():
		assert_eq(w.hands[p].size(), 5, "neue Karten in der naechsten Bauphase")
	assert_ne(w.hands, old_hands)

func test_draw_sequence_is_seed_deterministic_over_rounds() -> void:
	var seq := []
	for run in 2:
		var w := MazeUtil.default_world(9)
		var all := []
		for round in 3:
			all.append(w.hands.duplicate(true))
			for p in w.roster:
				w.try_ready(p, true)
			w.step()
			var guard := 0
			while not w.director.in_build_phase() and guard < 100000:
				guard += 1
				for e in w.enemies:
					e.take_damage(w, 1 << 30, 0)
				w.step()
		seq.append(all)
	assert_eq(seq[0], seq[1])
	assert_ne(seq[0][0], seq[0][1], "jede Runde neue Karten")

func _kept(w: SimWorld, item: String, cell: Vector2i, player := 0) -> void:
	w.hands[player] = [item]
	_place(w, item, cell, player)
	_cmd(w, KeepCommand.make(player, 0, w.tick * 10 + 2, cell))

func test_combine_two_equal_towers_to_next_tier() -> void:
	var w := _world()
	_kept(w, "single", Vector2i(20, 20))
	_kept(w, "single", Vector2i(21, 20))
	assert_eq(w.next_tier_id("single"), "single_2")
	assert_eq(w.next_tier_id("single_3"), "")
	var n := w.buildings.size()
	var v := w.map.fields_version
	_cmd(w, CombineCommand.make(0, 0, 90, Vector2i(20, 20), Vector2i(21, 20)))
	var nt := w.building_at(Vector2i(20, 20))
	assert_eq(nt.def_id, "single_2")
	assert_eq((nt as Tower).tier, 2)
	assert_true(w.building_at(Vector2i(21, 20)) == null, "zweiter Turm ist weg")
	assert_true(not w.map.is_solid(Vector2i(21, 20)), "Kachel wieder frei (Maze-Aenderung)")
	assert_true(w.map.is_solid(Vector2i(20, 20)))
	assert_true(w.map.fields_version > v, "Felder neu berechnet")
	assert_true(w.map.path_exists())
	assert_eq(w.events[-1]["type"], "tower_combined")
	assert_true((nt as Tower).damage > 5, "hoehere Stufe staerker")
	# Tier 2 + Tier 2 -> Tier 3, danach Schluss
	_kept(w, "single", Vector2i(22, 20))
	_kept(w, "single", Vector2i(23, 20))
	_cmd(w, CombineCommand.make(0, 0, 91, Vector2i(22, 20), Vector2i(23, 20)))
	_cmd(w, CombineCommand.make(0, 0, 92, Vector2i(20, 20), Vector2i(22, 20)))
	assert_eq(w.building_at(Vector2i(20, 20)).def_id, "single_3")
	w.try_build(0, "single_3", Vector2i(24, 20))   # direkte API: zweiter Turm der hoechsten Stufe
	_cmd(w, CombineCommand.make(0, 0, 94, Vector2i(20, 20), Vector2i(24, 20)))
	assert_eq(w.events[-1]["reason"], "max", "hoechste Stufe")
	assert_eq(w.building_at(Vector2i(20, 20)).def_id, "single_3")

func test_combine_rejections() -> void:
	var w := _world()
	_kept(w, "single", Vector2i(20, 20))
	_kept(w, "area", Vector2i(21, 20))
	_kept(w, "single", Vector2i(22, 20), 1)
	w.hands[0] = ["single"]
	_place(w, "single", Vector2i(23, 20))   # noch nicht entschieden
	var cases := [
		[0, Vector2i(20, 20), Vector2i(21, 20), "mismatch"],
		[0, Vector2i(20, 20), Vector2i(22, 20), "invalid"],    # Turm gehoert Spieler 1
		[0, Vector2i(20, 20), Vector2i(23, 20), "pending"],
		[0, Vector2i(20, 20), Vector2i(20, 20), "invalid"],
		[0, Vector2i(20, 20), Vector2i(30, 30), "invalid"],
	]
	var n := w.buildings.size()
	for c in cases:
		assert_eq(w.try_combine(c[0], c[1], c[2]), c[3], str(c))
	assert_eq(w.buildings.size(), n)
	assert_eq(w.preview_combine(0, Vector2i(20, 20), Vector2i(21, 20)), "mismatch")

func test_combine_and_keep_only_in_build_phase_and_sums_paid() -> void:
	var w := _world()
	w.try_build(0, "single", Vector2i(20, 20))   # direkte API: bezahlt (20)
	w.try_build(0, "single", Vector2i(21, 20))
	assert_eq(w.try_combine(0, Vector2i(20, 20), Vector2i(21, 20)), "")
	assert_eq(w.building_at(Vector2i(20, 20)).paid, 40, "bezahlter Wert = Summe")
	w.try_build(0, "single_2", Vector2i(22, 20))
	w.director.phase = WaveDirector.PHASE_WAVE
	assert_eq(w.try_combine(0, Vector2i(20, 20), Vector2i(22, 20)), "phase")
	assert_true(not w.try_keep(0, Vector2i(20, 20)))

func test_combine_command_is_budgeted() -> void:
	var w := _world()
	for i in 6:
		w.try_build(0, "single", Vector2i(20 + i, 20))
	for i in 3:
		w.submit(CombineCommand.make(0, 0, i, Vector2i(20 + 2 * i, 20), Vector2i(21 + 2 * i, 20)))
	w.step()
	var reasons := w.events.filter(func(e): return e["type"] == "combine_rejected").map(func(e): return e["reason"])
	assert_eq(reasons, ["budget"], "2 Aktionen je Spieler und Tick")

func test_slow_tower_slows_enemy() -> void:
	var w := _world()
	var e1 := w.spawn_enemy(0, 100000)
	w.try_build(0, "slow", Vector2i(6, 4))
	var w2 := _world()
	var e2 := w2.spawn_enemy(0, 100000)
	w.run(200)
	w2.run(200)
	assert_true(e1.slow_pm > 0, "Gegner wurde verlangsamt")
	var d1 := absi(e1.cur.x - 2) + absi(e1.cur.y - 2)
	var d2 := absi(e2.cur.x - 2) + absi(e2.cur.y - 2)
	assert_true(d1 < d2, "verlangsamter Gegner ist weniger weit: %d vs %d" % [d1, d2])

func test_slow_stacking_rules() -> void:
	var e := Enemy.new(0, MazeUtil.rules()["enemy_types"][0], 10, Vector2i(2, 2))
	e.apply_slow(300, 40)
	e.apply_slow(200, 100)   # schwaecher: ignoriert
	assert_eq([e.slow_pm, e.slow_left], [300, 40])
	e.apply_slow(300, 60)    # gleich: verlaengert
	assert_eq(e.slow_left, 60)
	e.apply_slow(500, 10)    # staerker: ersetzt
	assert_eq([e.slow_pm, e.slow_left], [500, 10])

func test_poison_dot_kills_and_pays_poison_owner() -> void:
	var w := MazeUtil.world(1, 100)
	w.try_build(1, "poison", Vector2i(6, 4))
	var gold1 := w.gold_of(1)
	var e := w.spawn_enemy(0, 30)
	var hp0 := e.hp
	w.run(60)
	assert_true(e.hp < hp0 or not e.alive)
	var dot_ticks := 0
	while e.alive and dot_ticks < 600:
		w.step()
		dot_ticks += 1
	assert_true(not e.alive, "Gift allein toetet irgendwann")
	assert_eq(w.gold_of(1), gold1 + 4, "Kill-Gold an den Besitzer des Giftturms")

func test_poison_stacking_rules() -> void:
	var e := Enemy.new(0, MazeUtil.rules()["enemy_types"][0], 10, Vector2i(2, 2))
	e.apply_poison(2, 60, 0)
	e.apply_poison(1, 99, 1)   # schwaecher: ignoriert
	assert_eq([e.poison_dmg, e.poison_left, e.poison_owner], [2, 60, 0])
	e.apply_poison(5, 30, 1)   # staerker: ersetzt (auch Besitzer)
	assert_eq([e.poison_dmg, e.poison_left, e.poison_owner], [5, 30, 1])

func test_stone_never_fires_and_blocks() -> void:
	var w := _world()
	w.try_build(0, "stone", Vector2i(6, 4))
	w.spawn_enemy(0, 50)
	w.run(300)
	assert_eq(w.fired.size(), 0)
	assert_eq(w.kills, 0)

func test_effects_survive_snapshot_and_stay_in_sync() -> void:
	var shop := MazeUtil.shop()
	var w := MazeUtil.world(4)
	var rules := w.rules
	w.try_build(0, "slow", Vector2i(6, 4))
	w.try_build(1, "poison", Vector2i(7, 4))
	w.hands[0] = ["single", "area"]
	_place(w, "single", Vector2i(20, 20))
	for i in 3:
		w.spawn_enemy(0, 5000)
	w.run(120)
	var any_effect := false
	for e in w.enemies:
		any_effect = any_effect or e.slow_left > 0 or e.poison_left > 0
	assert_true(any_effect, "Szenario hat Effekte")
	var r := SimWorld.from_dict(w.to_dict(), rules, shop)
	assert_true(r != null)
	assert_eq(r.state_hash(), w.state_hash())
	assert_eq(r.hands, w.hands)
	assert_eq(r.drawn, w.drawn)
	w.run(200)
	r.run(200)
	assert_eq(r.state_hash(), w.state_hash())

func test_snapshot_rejects_bad_hands_drawn_and_effects() -> void:
	var rules := MazeUtil.rules()
	var shop := MazeUtil.shop()
	var base := MazeUtil.world(4)
	base.hands[0] = ["single"]
	_place(base, "single", Vector2i(20, 20))
	base.spawn_enemy(0, 100)
	var bad := []
	var d := base.to_dict()
	d["hands"][0].append("gibts_nicht")
	bad.append(d)
	d = base.to_dict()
	d["hands"][0] = ["stone"]   # nicht im Pool
	bad.append(d)
	d = base.to_dict()
	d["hands"][1] = ["single", "single", "single", "single", "single", "single"]
	bad.append(d)
	d = base.to_dict()
	d["drawn"][1] = d["drawn"][0].duplicate()   # Turm gehoert Spieler 0
	bad.append(d)
	d = base.to_dict()
	d["drawn"][0] = [9999]
	bad.append(d)
	d = base.to_dict()
	d["hands"].pop_back()
	bad.append(d)
	d = base.to_dict()
	for e in d["entities"]:
		if e["kind"] == "enemy":
			e["slow_pm"] = 1000
	bad.append(d)
	d = base.to_dict()
	for e in d["entities"]:
		if e["kind"] == "enemy":
			e["poison_left"] = -1
	bad.append(d)
	for i in bad.size():
		assert_eq(SimWorld.from_dict(bad[i], rules, shop), null, "ungueltiger Snapshot %d" % i)
	assert_true(SimWorld.from_dict(base.to_dict(), rules, shop) != null)

func test_hash_covers_hands_and_drawn() -> void:
	var a := MazeUtil.world(2)
	var b := MazeUtil.world(2)
	assert_eq(a.state_hash(), b.state_hash())
	b.hands[1][0] = "poison" if b.hands[1][0] != "poison" else "single"
	assert_ne(a.state_hash(), b.state_hash(), "Hand im Hash")
	var c := MazeUtil.world(2)
	c.hands[0] = ["single"]
	_place(c, "single", Vector2i(20, 20))
	var d := MazeUtil.world(2)
	d.hands[0] = ["single"]
	_place(d, "single", Vector2i(20, 20))
	assert_eq(c.state_hash(), d.state_hash())
	d.drawn[0] = []
	assert_ne(c.state_hash(), d.state_hash(), "drawn im Hash")

func test_tier_data_is_consistent() -> void:
	var shop := MazeUtil.shop()
	var w := MazeUtil.world(1)
	for id in shop:
		var d: Dictionary = shop[id]
		var n := w.next_tier_id(id)
		if n != "":
			assert_eq(shop[n]["type"], d["type"])
			assert_eq(shop[n]["tier"], d["tier"] + 1)
			assert_true(shop[n]["damage"] > d["damage"], "%s -> %s staerker" % [id, n])
	for pid in w.rules["draw"]["pool"]:
		assert_eq(shop[pid]["tier"], 1)
		assert_true(w.next_tier_id(pid) != "", "%s hat eine hoehere Stufe" % pid)
	assert_true(shop["stone"]["buyable"] and not shop["single"]["buyable"])

func test_draw_data_validation_rejects_bad_pool() -> void:
	var shop := MazeUtil.shop()
	var r := MazeUtil.rules()
	r["draw"]["pool"] = ["single_2"]   # Stufe 2 darf nicht gezogen werden
	assert_ne(SimWorld.data_error(r, shop), "")
	r = MazeUtil.rules()
	r["draw"]["pool"] = ["gibts_nicht"]
	assert_ne(SimWorld.data_error(r, shop), "")
	r = MazeUtil.rules()
	r["draw"]["stone"] = "single"
	assert_ne(SimWorld.data_error(r, shop), "")
	r = MazeUtil.rules()
	r["draw"]["count"] = 0
	assert_ne(SimWorld.data_error(r, shop), "")
	r = MazeUtil.rules()
	r.erase("draw")
	assert_ne(SimWorld.data_error(r, shop), "")
	var s2 := MazeUtil.shop()
	s2["single_2"]["tier"] = 1   # Typ/Stufe doppelt
	assert_ne(SimWorld.data_error(MazeUtil.rules(), s2), "")
	s2 = MazeUtil.shop()
	s2["slow"].erase("slow_ticks")
	assert_ne(SimWorld.data_error(MazeUtil.rules(), s2), "")
	assert_eq(SimWorld.data_error(MazeUtil.rules(), shop), "")

func test_commands_roundtrip_through_wire() -> void:
	CommandCatalog.register_all()
	var k := Command.from_dict(KeepCommand.make(2, 5, 3, Vector2i(7, 8)).to_dict())
	assert_true(k is KeepCommand and k.cell == Vector2i(7, 8) and k.player_id == 2)
	var c := Command.from_dict(CombineCommand.make(1, 6, 4, Vector2i(1, 2), Vector2i(3, 4)).to_dict())
	assert_true(c is CombineCommand and c.cell == Vector2i(1, 2) and c.other == Vector2i(3, 4))

func test_runner_api_places_keeps_and_combines() -> void:
	var r := LevelRunner.new()
	assert_true(r.start(11))
	var w := (r.sim as SimWorld)
	w.hands[0] = ["single", "single", "area"]
	var cells: Array[Vector2i] = [Vector2i(20, 20), Vector2i(21, 20), Vector2i(22, 20)]
	var items := ["single", "single", "area"]
	for i in 3:   # ein Command je Frame (Budget: 2 wegrechnende Aktionen je Spieler und Tick)
		MaulActions.build(r, items[i], cells[i])
		r._process(LevelRunner.TICK_DT)
	for i in 30:
		r._process(LevelRunner.TICK_DT)
	assert_eq(w.drawn[0].size(), 3, "drei platziert")
	MaulActions.keep(r, cells[0])
	for i in 30:
		r._process(LevelRunner.TICK_DT)
	assert_eq(w.building_at(cells[0]).def_id, "single")
	assert_eq(w.building_at(cells[1]).def_id, "stone")
	# zweiter gleicher Turm: ueber die direkte API (die Hand ist verfallen), dann Kombinieren per Runner
	w.try_build(0, "single", Vector2i(23, 20))
	MaulActions.combine(r, cells[0], Vector2i(23, 20))
	for i in 30:
		r._process(LevelRunner.TICK_DT)
	assert_eq(w.building_at(cells[0]).def_id, "single_2")
	assert_true(w.building_at(Vector2i(23, 20)) == null)
	r.free()
