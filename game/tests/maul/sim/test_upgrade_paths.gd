extends "res://tests/test_case.gd"
## Upgrade-Pfade (ADR-0023): 5 Stufen, ab Stufe 3 Pfad A/B als dauerhafte Wahl, Zielart-Erweiterung, Ablehnungen,
## Determinismus, Snapshot/Hash, Wire, Datenvalidierung.

const CELL := Vector2i(20, 20)

func _world(faction := "elves", gold := 100000, seed_value := 3) -> SimWorld:
	var w := MazeUtil.world(seed_value, gold)
	w.set_factions([0], [faction])
	return w

func _up(w: SimWorld, cell: Vector2i, path := "") -> void:
	w.submit(UpgradeCommand.make(0, w.tick, w.tick * 10 + 1, cell, path))
	w.step()

func _tower(w: SimWorld, item: String, upto := 2) -> void:
	assert_eq(w.try_build(0, item, CELL, true), "")
	for i in upto - 1:
		assert_eq(w.try_upgrade(0, CELL), "")

func test_path_required_at_tier_two_and_choice_is_permanent() -> void:
	var w := _world()
	_tower(w, "elves_ranger")
	assert_eq(w.upgrade_paths("elves_ranger_2"), ["a", "b"] as Array[String])
	assert_eq(w.try_upgrade(0, CELL), "path", "Stufe 2 -> 3 braucht die Pfadwahl")
	assert_eq(w.try_upgrade(0, CELL, "c"), "path")
	var gold := w.gold_of(0)
	assert_eq(w.try_upgrade(0, CELL, "a"), "")
	assert_eq(w.building_at(CELL).def_id, "elves_ranger_3a")
	assert_eq(w.gold_of(0), gold - w.shop_defs["elves_ranger_3a"]["cost"])
	assert_eq(w.upgrade_paths("elves_ranger_3a"), [""] as Array[String], "danach linear weiter auf dem Pfad")
	assert_eq(w.try_upgrade(0, CELL, "b"), "path", "falscher Pfad nach der Wahl")
	assert_eq(w.try_upgrade(0, CELL, "a"), "")
	assert_eq(w.try_upgrade(0, CELL), "")
	assert_eq(w.building_at(CELL).def_id, "elves_ranger_5a")
	assert_eq(w.try_upgrade(0, CELL), "locked", "Meisterstufe 6 ist gesperrt (Welle/Kills)")
	w.director.wave = 40
	(w.building_at(CELL) as Tower).kills = 500
	for i in 3:
		assert_eq(w.try_upgrade(0, CELL), "")
	assert_eq(w.building_at(CELL).def_id, "elves_ranger_8a")
	assert_eq(w.try_upgrade(0, CELL), "max")
	assert_eq(w.try_upgrade(0, CELL, "a"), "max")
	assert_eq(w.upgrade_paths("elves_ranger_8a").size(), 0)

func test_path_given_on_linear_step_is_rejected() -> void:
	var w := _world()
	assert_eq(w.try_build(0, "elves_ranger", CELL, true), "")
	assert_eq(w.try_upgrade(0, CELL, "a"), "path", "Stufe 1 -> 2 ist linear")
	assert_eq(w.building_at(CELL).def_id, "elves_ranger")
	assert_eq(w.try_upgrade(0, CELL), "")

func test_paid_is_sum_along_chosen_path_and_sell_refunds_half() -> void:
	var w := _world()
	_tower(w, "orcs_totem" if false else "elves_prism")
	w.try_upgrade(0, CELL, "b")
	w.try_upgrade(0, CELL)
	var total := 0
	for id in ["elves_prism", "elves_prism_2", "elves_prism_3b", "elves_prism_4b"]:
		total += int(w.shop_defs[id]["cost"])
	assert_eq(w.building_at(CELL).paid, total)
	var gold := w.gold_of(0)
	assert_true(w.try_sell(0, CELL))
	assert_eq(w.gold_of(0), gold + total / 2)

func test_upgrade_can_extend_targets_to_air() -> void:
	var w := _world()
	assert_eq(w.shop_defs["elves_prism"]["targets"], "ground")
	_tower(w, "elves_prism")
	assert_eq((w.building_at(CELL) as Tower).targets, "ground")
	w.try_upgrade(0, CELL, "b")   # Himmelsprisma: greift ab Stufe 3 auch Luft an
	assert_eq((w.building_at(CELL) as Tower).targets, "both")
	var w2 := _world()
	_tower(w2, "elves_prism")
	w2.try_upgrade(0, CELL, "a")
	assert_eq((w2.building_at(CELL) as Tower).targets, "ground", "Pfad A bleibt Bodenturm")
	assert_ne(w.state_hash(), w2.state_hash())

func test_path_tower_hits_air_after_upgrade() -> void:
	var w := _world()
	_tower(w, "elves_prism")
	w.try_upgrade(0, CELL, "b")
	var t := w.building_at(CELL) as Tower
	assert_eq(t.targets, "both")
	assert_eq(t.path, "b")

func test_upgrade_rejections_gold_phase_area_other_player() -> void:
	var w := _world("elves", 100000)
	_tower(w, "elves_ranger")
	w.golds[0] = 1
	assert_eq(w.try_upgrade(0, CELL, "a"), "gold")
	assert_eq(w.building_at(CELL).def_id, "elves_ranger_2")
	w.golds[0] = 100000
	assert_eq(w.try_upgrade(1, CELL, "a"), "invalid", "fremder Turm")
	w.director.phase = WaveDirector.PHASE_WAVE
	assert_eq(w.try_upgrade(0, CELL, "a"), "phase")
	assert_eq(w.building_at(CELL).def_id, "elves_ranger_2")

func test_command_with_path_through_wire_and_rejection_events() -> void:
	var c := UpgradeCommand.make(2, 9, 4, CELL, "b")
	var back := Wire.decode_commands(Wire.encode_commands([c]), 2, 0)
	assert_eq(back.size(), 1)
	assert_eq((back[0] as UpgradeCommand).path, "b")
	for bad in ["c", "A", 5, null, "ab"]:
		var d := c.to_dict()
		d["pa"] = bad
		assert_eq(Wire.decode_commands([d], 2, 0).size(), 0, "ungueltiger Pfad %s" % str(bad))
	var d2 := c.to_dict()
	d2.erase("pa")
	assert_eq(Wire.decode_commands([d2], 2, 0).size(), 0, "Pfad Pflichtfeld")
	var w := _world()
	_tower(w, "elves_ranger")
	w.events.clear()
	_up(w, CELL)   # ohne Pfad bei Verzweigung
	var rej := ""
	for ev in w.events:
		if ev["type"] == "upgrade_rejected":
			rej = ev["reason"]
	assert_eq(rej, "path")
	_up(w, CELL, "a")
	assert_eq(w.building_at(CELL).def_id, "elves_ranger_3a")

func test_paths_are_deterministic_and_snapshot_roundtrips() -> void:
	var hashes := []
	for k in 2:
		var w := _world("humans", 5000, 9)
		for i in 30:
			w.submit(BuildCommand.make(0, w.tick, i, "humans_cannon", Vector2i(8 + i % 10, 12 + i / 10)))
			w.step()
		for b in w.buildings.duplicate():
			if b.alive:
				_up(w, b.cell)
				_up(w, b.cell, "a" if b.id % 2 == 0 else "b")
				_up(w, b.cell)
		hashes.append(w.state_hash())
	assert_eq(hashes[0], hashes[1])
	var w2 := _world()
	_tower(w2, "elves_starfall")
	w2.try_upgrade(0, CELL, "b")
	w2.try_upgrade(0, CELL)
	w2.step()   # tote Vorstufen bereinigen
	var rules := w2.rules.duplicate(true)
	var shop := MazeUtil.shop()
	var d := w2.to_dict()
	var r := SimWorld.from_dict(bytes_to_var(var_to_bytes(d)), rules, shop)
	assert_true(r != null)
	assert_eq(r.state_hash(), w2.state_hash())
	assert_eq(r.building_at(CELL).def_id, "elves_starfall_4b")
	assert_eq((r.building_at(CELL) as Tower).targets, "both")
	var bad := d.duplicate(true)
	for ed in bad["entities"]:
		if ed["kind"] == "tower":
			ed["paid"] -= 1
	assert_ne(SimWorld.snapshot_error(bad, shop, rules), "", "paid muss der Summe der Pfadkette entsprechen")
	bad = d.duplicate(true)
	for ed in bad["entities"]:
		if ed["kind"] == "tower":
			ed["def"] = "elves_starfall_4a"   # Pfad-Definition mit Werten/paid des anderen Pfads
	assert_ne(SimWorld.snapshot_error(bad, shop, rules), "")

func test_content_hash_covers_path_data() -> void:
	var r := MazeUtil.rules()
	var shop := MazeUtil.shop()
	var h := SimWorld.content_hash_of(r, shop)
	var s2 := shop.duplicate(true)
	s2["elves_ranger_4b"]["cost"] += 1
	assert_ne(SimWorld.content_hash_of(r, s2), h)
	s2 = shop.duplicate(true)
	s2["elves_prism_3b"]["targets"] = "ground"
	assert_ne(SimWorld.content_hash_of(r, s2), h)

func test_data_validation_of_paths() -> void:
	var r := MazeUtil.rules()
	var shop := MazeUtil.shop()
	assert_eq(SimWorld.data_error(r, shop), "")
	var bad := shop.duplicate(true)
	bad["elves_ranger_3a"]["path"] = "c"
	assert_ne(SimWorld.data_error(r, bad), "", "unbekannter Pfad")
	bad = shop.duplicate(true)
	bad.erase("elves_ranger_3b")
	assert_ne(SimWorld.data_error(r, bad), "", "Pfad A ohne Pfad B")
	bad = shop.duplicate(true)
	bad.erase("elves_ranger_4a")
	assert_ne(SimWorld.data_error(r, bad), "", "Pfad-Kette unterbrochen (5a ohne 4a)")
	bad = shop.duplicate(true)
	bad["elves_ranger_2"]["path"] = "a"
	assert_ne(SimWorld.data_error(r, bad), "", "Pfade erst ab Stufe 3")
	bad = shop.duplicate(true)
	bad["elves_ranger_4b"]["targets"] = "ground"
	assert_ne(SimWorld.data_error(r, bad), "", "Upgrade darf Luftziel nicht verlieren")
	bad = shop.duplicate(true)
	bad["elves_ranger_9"] = bad["elves_ranger_8a"].duplicate(true)
	bad["elves_ranger_9"]["id"] = "elves_ranger_9"
	bad["elves_ranger_9"]["tier"] = 9
	assert_ne(SimWorld.data_error(r, bad), "", "Stufe 9 gibt es nicht")

func test_every_faction_tower_has_two_paths_and_five_tiers_and_each_faction_keeps_air() -> void:
	var shop := MazeUtil.shop()
	var r := MazeUtil.game_rules()
	for f in r["factions"]:
		var air_types := {}
		for id in f["pool"]:
			var t: String = shop[id]["type"]
			for tier in range(3, 9):
				for p in ["a", "b"]:
					assert_true(shop.has("%s_%d%s" % [t, tier, p]), "%s_%d%s fehlt" % [t, tier, p])
			assert_true(shop.has(t + "_2"))
			if shop[id]["targets"] == "both":
				air_types[t] = true
		assert_true(air_types.size() >= 2, "%s: mindestens 2 Luft-Typen" % f["id"])

func test_upgrade_costs_rise_steeply_per_tier() -> void:
	var shop := MazeUtil.shop()
	var r := MazeUtil.game_rules()
	for f in r["factions"]:
		for id in f["pool"]:
			var t: String = shop[id]["type"]
			for p in ["a", "b"]:
				var prev := int(shop[t + "_2"]["cost"])
				assert_true(prev >= int(shop[t]["cost"]) / 2)
				for tier in range(3, 9):
					var c := int(shop["%s_%d%s" % [t, tier, p]]["cost"])
					assert_true(c >= prev, "%s %s: Preis Stufe %d sinkt" % [t, p, tier])
					prev = c
				assert_true(prev * 10 >= 16 * int(shop[t + "_2"]["cost"]), "%s %s: Stufe 5 mind. 1,6x so teuer wie Stufe 2" % [t, p])
