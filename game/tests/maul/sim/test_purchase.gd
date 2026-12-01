extends "res://tests/test_case.gd"
## Kaufmodell (ADR-0022): Tuerme mit Gold kaufen, in place verbessern (max. Stufe 3), Verkauf 50 % des investierten Golds,
## Steine als Wegblocker, Manipulation (Command-Missbrauch), Invarianten (Gold nie negativ), Determinismus, Snapshot.

const CELL := Vector2i(20, 20)

func _world(gold := 1000, seed_value := 3) -> SimWorld:
	return MazeUtil.world(seed_value, gold)

func _cmd(w: SimWorld, c: Command) -> void:
	w.submit(c)
	w.step()

func test_buy_costs_gold_and_places_tower() -> void:
	var w := _world(100)
	_cmd(w, BuildCommand.make(0, w.tick, 1, "single", CELL))
	assert_true(w.building_at(CELL) != null)
	assert_eq(w.gold_of(0), 80)
	assert_eq(w.building_at(CELL).paid, 20)

func test_buy_many_as_gold_allows_and_no_more() -> void:
	var w := _world(100)
	var n := 0
	for i in 10:
		w.submit(BuildCommand.make(0, w.tick, i, "single", Vector2i(10 + i, 20)))
		w.step()
		n = w.buildings.size()
	assert_eq(n, 5, "100 Gold = 5 Tuerme zu 20")
	assert_eq(w.gold_of(0), 0)
	assert_eq(w.try_build(0, "single", Vector2i(30, 20), true), "gold")

func test_stone_costs_10_and_sells_for_5() -> void:
	var w := _world(100)
	_cmd(w, BuildCommand.make(0, w.tick, 1, "stone", CELL))
	assert_eq(w.gold_of(0), 90)
	_cmd(w, SellCommand.make(0, w.tick, 2, CELL))
	assert_eq(w.gold_of(0), 95)
	assert_true(w.building_at(CELL) == null)

func test_upgrade_five_tiers_with_path_in_place() -> void:
	var w := _world(1000)
	w.set_factions([0], ["elves"])
	_cmd(w, BuildCommand.make(0, w.tick, 1, "elves_ranger", CELL))
	var path_before := w.map.path_length()
	var gold := w.gold_of(0)
	_cmd(w, UpgradeCommand.make(0, w.tick, 2, CELL))
	assert_eq(w.building_at(CELL).def_id, "elves_ranger_2")
	assert_eq(w.gold_of(0), gold - w.shop_defs["elves_ranger_2"]["cost"])
	_cmd(w, UpgradeCommand.make(0, w.tick, 3, CELL, "b"))
	assert_eq(w.building_at(CELL).def_id, "elves_ranger_3b")
	_cmd(w, UpgradeCommand.make(0, w.tick, 4, CELL))
	_cmd(w, UpgradeCommand.make(0, w.tick, 5, CELL))
	assert_eq(w.building_at(CELL).def_id, "elves_ranger_5b")
	assert_eq((w.building_at(CELL) as Tower).tier, 5)
	assert_eq((w.building_at(CELL) as Tower).path, "b")
	assert_eq(w.map.path_length(), path_before, "Upgrade veraendert den Weg nicht")
	assert_true(w.map.is_solid(CELL), "Kachel bleibt Hindernis")
	var alive := 0
	for b in w.buildings:
		if b.alive:
			alive += 1
	assert_eq(alive, 1, "genau ein Turm auf der Kachel")

func test_upgrade_rejections() -> void:
	var w := _world(1000)
	# ohne Turm
	assert_eq(w.try_upgrade(0, CELL), "invalid")
	w.try_build(0, "single", CELL)
	# ohne Gold
	w.golds[0] = 5
	assert_eq(w.try_upgrade(0, CELL), "gold")
	assert_eq(w.gold_of(0), 5)
	assert_eq(w.building_at(CELL).def_id, "single")
	# ueber Stufe 3
	w.golds[0] = 100000
	assert_eq(w.try_upgrade(0, CELL), "")
	assert_eq(w.try_upgrade(0, CELL), "")
	assert_eq(w.try_upgrade(0, CELL), "max")
	assert_eq(w.building_at(CELL).def_id, "single_3")
	# Stein hat keine Stufen
	w.try_build(0, "stone", CELL + Vector2i(1, 0))
	assert_eq(w.try_upgrade(0, CELL + Vector2i(1, 0)), "max")
	# fremder Turm
	assert_eq(w.try_upgrade(1, CELL), "invalid")
	# ungueltiger Spieler
	assert_eq(w.try_upgrade(-1, CELL), "invalid")
	assert_eq(w.try_upgrade(99, CELL), "invalid")

func test_upgrade_rejected_in_wave_phase() -> void:
	var w := _world(1000)
	w.try_build(0, "single", CELL)
	w.director.phase = WaveDirector.PHASE_WAVE
	assert_eq(w.try_upgrade(0, CELL), "phase")
	assert_eq(w.building_at(CELL).def_id, "single")

func test_upgrade_rejected_in_foreign_area() -> void:
	var r := MazeUtil.game_rules()
	r["wave"]["first_build_ticks"] = 10000000
	r["start_gold"] = 100000
	var w := SimWorld.new(4)
	w.setup(r, MazeUtil.shop())
	w.set_roster([0, 1])
	var foreign := Vector2i(-1, -1)
	for y in w.map.height:
		for x in w.map.width:
			if foreign.x < 0 and w.map.area_owner(Vector2i(x, y)) == 1 and w.can_build_at(Vector2i(x, y)):
				foreign = Vector2i(x, y)
	assert_true(foreign.x >= 0)
	w.place_building(w.shop_defs["single"], foreign, 0)   # Turm von 0 im Bereich von 1 (Manipulation)
	assert_eq(w.try_upgrade(0, foreign), "area")
	w.submit(UpgradeCommand.make(0, 0, 1, foreign))
	w.step()
	assert_eq(w.building_at(foreign).def_id, "single")

func test_upgrade_command_rejection_event_and_wire() -> void:
	var w := _world(1000)
	w.golds[0] = 0
	w.try_build(0, "single", CELL)
	w.submit(UpgradeCommand.make(0, w.tick, 1, Vector2i(5, 5)))
	w.step()
	var rej := false
	for ev in w.events:
		rej = rej or ev["type"] == "upgrade_rejected"
	assert_true(rej)
	var c := UpgradeCommand.make(1, 7, 3, CELL)
	var back := Wire.decode_commands(Wire.encode_commands([c]), 1, 0)
	assert_eq(back.size(), 1)
	assert_eq((back[0] as UpgradeCommand).cell, CELL)
	assert_eq(Wire.decode_commands([{"t": "upgrade", "s": 1, "cx": "a", "cy": 1}], 1, 0).size(), 0)

func test_sell_refunds_half_of_total_invested() -> void:
	var w := _world(1000)
	_cmd(w, BuildCommand.make(0, w.tick, 1, "single", CELL))
	_cmd(w, UpgradeCommand.make(0, w.tick, 2, CELL))
	_cmd(w, UpgradeCommand.make(0, w.tick, 3, CELL))
	var invested: int = w.shop_defs["single"]["cost"] + w.shop_defs["single_2"]["cost"] + w.shop_defs["single_3"]["cost"]
	assert_eq(w.building_at(CELL).paid, invested)
	var gold := w.gold_of(0)
	_cmd(w, SellCommand.make(0, w.tick, 4, CELL))
	assert_eq(w.gold_of(0), gold + invested / 2)
	assert_eq(w.gold_of(0), 1000 - invested + invested / 2)

func test_only_own_faction_and_buyable_items_by_command() -> void:
	var w := _world(1000)
	w.set_factions([0], ["undead"])
	assert_eq(w.try_build(0, "elves_ranger", CELL, true), "unavailable")
	assert_eq(w.try_build(0, "undead_ghost_2", CELL, true), "unavailable", "Upgrade-Stufe nicht direkt kaufbar")
	assert_eq(w.try_build(0, "single", CELL, true), "unavailable", "neutraler Pool gehoert nicht zur Fraktion")
	assert_eq(w.try_build(0, "undead_ghost", CELL, true), "")

func test_gold_never_negative_under_random_commands() -> void:
	var w := _world(150, 11)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var items := ["single", "area", "stone", "slow", "poison", "single_2", "elves_vine"]
	for i in 600:
		var p := rng.randi() % 4
		var cell := Vector2i(rng.randi_range(6, 30), rng.randi_range(6, 30))
		match rng.randi() % 3:
			0: w.submit(BuildCommand.make(p, w.tick, i, items[rng.randi() % items.size()], cell))
			1: w.submit(UpgradeCommand.make(p, w.tick, i, cell))
			2: w.submit(SellCommand.make(p, w.tick, i, cell))
		w.step()
		for g in w.golds:
			assert_true(g >= 0, "Gold negativ bei Tick %d" % w.tick)
	assert_true(w.map.path_exists())

func test_economy_is_deterministic_with_upgrades() -> void:
	var hashes := []
	for k in 2:
		var w := _world(400, 9)
		for i in 300:
			if i % 10 == 0:
				w.submit(BuildCommand.make(0, w.tick, i, "single" if i % 20 == 0 else "stone", Vector2i(8 + (i / 10) % 20, 12)))
			if i % 30 == 5:
				w.submit(UpgradeCommand.make(0, w.tick, 1000 + i, Vector2i(8 + (i / 30) * 3 % 20, 12)))
			w.step()
		hashes.append(w.state_hash())
	assert_eq(hashes[0], hashes[1])

func test_snapshot_with_upgraded_towers_and_paid_manipulation() -> void:
	var w := _world(2000)
	w.set_factions([0], ["orcs"])
	_cmd(w, BuildCommand.make(0, w.tick, 1, "orcs_axe", CELL))
	_cmd(w, UpgradeCommand.make(0, w.tick, 2, CELL))
	var rules := w.rules.duplicate(true)
	var shop := MazeUtil.shop()
	var d := w.to_dict()
	var r := SimWorld.from_dict(bytes_to_var(var_to_bytes(d)), rules, shop)
	assert_true(r != null)
	assert_eq(r.state_hash(), w.state_hash())
	assert_eq(r.building_at(CELL).def_id, "orcs_axe_2")
	assert_eq(r.building_at(CELL).paid, w.building_at(CELL).paid)
	var bad := d.duplicate(true)
	for ed in bad["entities"]:
		if ed["kind"] == "tower":
			ed["paid"] = 99999   # Verkaufs-Exploit
	assert_ne(SimWorld.snapshot_error(bad, shop, rules), "")
	assert_eq(SimWorld.snapshot_error(d, shop, rules), "")

func test_content_hash_covers_upgrade_costs() -> void:
	var r := MazeUtil.rules()
	var shop := MazeUtil.shop()
	var h := SimWorld.content_hash_of(r, shop)
	var s2 := shop.duplicate(true)
	s2["single_2"]["cost"] += 1
	assert_ne(SimWorld.content_hash_of(r, s2), h)

func test_no_hand_or_draw_state_left() -> void:
	var w := _world()
	assert_true(not ("hands" in w) and not ("drawn" in w))
	assert_true(not w.to_dict().has("hands"))
	assert_true(not Command._registry.has("keep") and not Command._registry.has("combine"))
	for name in w.rng.get_state()["state"]:
		assert_true(not String(name).begins_with("draw_"), "kein Draw-RNG-Stream")

func test_coop_with_zones_buy_and_upgrade_stays_synced() -> void:
	var r := MazeUtil.game_rules()
	r["wave"]["first_build_ticks"] = 10000000
	var a := SimWorld.new(8)
	var b := SimWorld.new(8)
	for w in [a, b]:
		w.setup(r.duplicate(true), MazeUtil.shop())
		w.set_roster([0, 1])
		w.set_factions([0, 1], ["humans", "orcs"])
	for t in 400:
		for w in [a, b]:
			if t % 20 == 0:
				for p in 2:
					var cell := Vector2i(-1, -1)
					for y in w.map.height:
						for x in w.map.width:
							if cell.x < 0 and w.map.area_owner(Vector2i(x, y)) == p and w.can_build_at(Vector2i(x, y)) and (x + y + t / 20) % 5 == 0:
								cell = Vector2i(x, y)
					if cell.x >= 0:
						w.submit(BuildCommand.make(p, w.tick, t + p, w.shop_items(p)[(t / 20) % 4], cell))
			if t % 60 == 10:
				for bd in w.buildings:
					if bd.alive:
						w.submit(UpgradeCommand.make(bd.owner_id, w.tick, 5000 + t + bd.id, bd.cell))
						break
			w.step()
	assert_eq(a.state_hash(), b.state_hash())
	assert_true(a.buildings.size() > 3)
	for g in a.golds:
		assert_true(g >= 0)
