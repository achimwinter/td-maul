extends "res://tests/test_case.gd"
## Meisterstufen 6-8 (ADR-0024): Freischaltbedingungen (Welle, Kills des Turms), Ablehnung "locked", Kill-Zaehler in Hash/Snapshot,
## neue Effekte (Mehrfachschuss, Aura, Seelen-Ernte), Datenvalidierung, Determinismus.

const CELL := Vector2i(20, 20)

var _shop: Dictionary = MazeUtil.shop()

func _world(faction := "elves", gold := 1000000, seed_value := 3) -> SimWorld:
	var w := MazeUtil.world(seed_value, gold)
	w.set_factions([0], [faction])
	return w

## Turm bis Stufe 5 auf Pfad `path` ausbauen.
func _tower5(w: SimWorld, type_item: String, path := "a") -> Tower:
	assert_eq(w.try_build(0, type_item, CELL, true), "")
	assert_eq(w.try_upgrade(0, CELL), "")
	for i in 3:
		assert_eq(w.try_upgrade(0, CELL, path if i == 0 else ""), "")
	return w.building_at(CELL) as Tower

func test_master_tiers_exist_for_every_faction_tower_with_unlock_data() -> void:
	var r := MazeUtil.game_rules()
	for f in r["factions"]:
		for id in f["pool"]:
			var t: String = _shop[id]["type"]
			for p in ["a", "b"]:
				var prev_w := 0
				var prev_k := 0
				for tier in range(6, 9):
					var d: Dictionary = _shop["%s_%d%s" % [t, tier, p]]
					assert_true(int(d.get("unlock_wave", 0)) > 0 and int(d.get("unlock_kills", 0)) > 0, "%s: Freischaltung fehlt" % d["id"])
					assert_true(d["unlock_wave"] >= prev_w and d["unlock_kills"] >= prev_k, "%s: Freischaltung sinkt" % d["id"])
					assert_true(d["unlock_wave"] <= 50, "%s: Welle jenseits des Siegs" % d["id"])
					prev_w = d["unlock_wave"]
					prev_k = d["unlock_kills"]
			for tier in range(1, 6):
				for p in ["", "a", "b"]:
					var d: Dictionary = _shop.get("%s_%d%s" % [t, tier, p] if tier > 1 else t, {})
					if not d.is_empty():
						assert_true(not (d.has("unlock_wave") or d.has("unlock_kills")), "%s: nur Meisterstufen haben Bedingungen" % d["id"])

func test_master_tiers_are_expensive_and_strong() -> void:
	var r := MazeUtil.game_rules()
	for f in r["factions"]:
		for id in f["pool"]:
			var t: String = _shop[id]["type"]
			for p in ["a", "b"]:
				var d5: Dictionary = _shop["%s_5%s" % [t, p]]
				var d8: Dictionary = _shop["%s_8%s" % [t, p]]
				assert_true(int(d8["cost"]) >= 4 * int(_shop[id]["cost"]), "%s: Stufe 8 mind. 4x Kaufpreis" % d8["id"])
				var s5 := TowerValue.effect_value(d5)
				var s8 := TowerValue.effect_value(d8)
				assert_true(s8 >= 1.5 * s5, "%s: Meisterstufe spuerbar maechtiger (%.0f vs %.0f)" % [d8["id"], s8, s5])

func test_locked_by_wave_then_kills_then_gold() -> void:
	var w := _world()
	var t := _tower5(w, "elves_ranger")
	var d6: Dictionary = _shop["elves_ranger_6a"]
	assert_eq(w.upgrade_cost(CELL), d6["cost"])
	assert_eq(w.try_upgrade(0, CELL), "locked")
	var unmet := w.upgrade_unmet(CELL)
	assert_eq(unmet.size(), 2)
	assert_eq(unmet[0], {"kind": "wave", "need": d6["unlock_wave"], "have": 0})
	assert_eq(unmet[1], {"kind": "kills", "need": d6["unlock_kills"], "have": 0})
	w.director.wave = d6["unlock_wave"]
	assert_eq(w.try_upgrade(0, CELL), "locked", "Welle allein genuegt nicht")
	assert_eq(w.upgrade_unmet(CELL).size(), 1)
	t.kills = d6["unlock_kills"] - 1
	assert_eq(w.preview_upgrade(0, CELL), "locked", "ein Kill fehlt")
	t.kills = d6["unlock_kills"]
	w.golds[0] = 0
	assert_eq(w.try_upgrade(0, CELL), "gold", "freigeschaltet, aber kein Gold")
	assert_true(w.upgrade_unmet(CELL).is_empty())
	w.golds[0] = 1000000
	assert_eq(w.try_upgrade(0, CELL), "")
	assert_eq(w.building_at(CELL).def_id, "elves_ranger_6a")
	assert_eq((w.building_at(CELL) as Tower).kills, d6["unlock_kills"], "Kills bleiben beim Upgrade")
	assert_eq(w.try_upgrade(0, CELL), "locked", "Stufe 7 braucht mehr")

func test_locked_rejection_event_through_command() -> void:
	var w := _world("humans")
	_tower5(w, "humans_crossbow", "b")
	w.events.clear()
	w.submit(UpgradeCommand.make(0, w.tick, 1, CELL, ""))
	w.step()
	var reasons := []
	for ev in w.events:
		if ev["type"] == "upgrade_rejected":
			reasons.append(ev["reason"])
	assert_eq(reasons, ["locked"])
	assert_eq(w.building_at(CELL).def_id, "humans_crossbow_5b")
	var mode := ModeRegistry.default_mode()
	for ev in w.events:
		if ev["type"] == "upgrade_rejected":
			assert_eq(mode.rejection_of(ev, 0)["reason"], "locked")

func test_kills_count_per_tower_and_enter_hash() -> void:
	var w := _world()
	assert_eq(w.try_build(0, "elves_ranger", Vector2i(5, 2), true), "")
	var h0 := w.state_hash()
	var e := w.spawn_enemy(0, 1)
	w.step()
	assert_true(not e.alive)
	var t := w.building_at(Vector2i(5, 2)) as Tower
	assert_eq(t.kills, 1)
	var w2 := _world()
	w2.try_build(0, "elves_ranger", Vector2i(5, 2), true)
	w2.spawn_enemy(0, 1000000)
	w2.step()
	assert_eq((w2.building_at(Vector2i(5, 2)) as Tower).kills, 0, "ohne Kill kein Zaehler")
	t.kills = 5
	var a := w.state_hash()
	t.kills = 6
	assert_ne(a, w.state_hash(), "Kills sind Teil des Hashes")
	assert_ne(h0, a)

func test_snapshot_roundtrip_and_validation_of_master_tower() -> void:
	var w := _world()
	var t := _tower5(w, "orcs_totem" if false else "elves_vine", "a")
	w.director.wave = 40
	t.kills = 100
	assert_eq(w.try_upgrade(0, CELL), "")
	w.step()
	var rules := w.rules.duplicate(true)
	var d := w.to_dict()
	var r := SimWorld.from_dict(bytes_to_var(var_to_bytes(d)), rules, _shop)
	assert_true(r != null)
	assert_eq(r.state_hash(), w.state_hash())
	assert_eq((r.building_at(CELL) as Tower).kills, 100)
	assert_eq(r.building_at(CELL).def_id, "elves_vine_6a")
	var bad: Dictionary = bytes_to_var(var_to_bytes(d))
	for ed in bad["entities"]:
		if ed["kind"] == "tower":
			ed["kills"] = 0
	assert_ne(SimWorld.snapshot_error(bad, _shop, rules), "", "Meisterstufe ohne die geforderten Kills")
	bad = bytes_to_var(var_to_bytes(d))
	for ed in bad["entities"]:
		if ed["kind"] == "wave_director":
			ed["wave"] = 1
	assert_ne(SimWorld.snapshot_error(bad, _shop, rules), "", "Meisterstufe vor der Freischaltwelle")
	bad = bytes_to_var(var_to_bytes(d))
	for ed in bad["entities"]:
		if ed["kind"] == "tower":
			ed.erase("kills")
	assert_ne(SimWorld.snapshot_error(bad, _shop, rules), "", "kills ist Pflicht")
	bad = bytes_to_var(var_to_bytes(d))
	for ed in bad["entities"]:
		if ed["kind"] == "tower":
			ed["kills"] = -1
	assert_ne(SimWorld.snapshot_error(bad, _shop, rules), "", "kills >= 0")

func test_data_validation_of_unlock_and_new_effects() -> void:
	var r := MazeUtil.rules()
	assert_eq(SimWorld.data_error(r, _shop), "")
	var bad := _shop.duplicate(true)
	bad["elves_ranger_5a"]["unlock_wave"] = 5
	assert_ne(SimWorld.data_error(r, bad), "", "Bedingungen erst ab Stufe 6")
	bad = _shop.duplicate(true)
	bad["elves_ranger_6a"]["unlock_kills"] = -1
	assert_ne(SimWorld.data_error(r, bad), "")
	bad = _shop.duplicate(true)
	bad["elves_ranger_6a"]["unlock_wave"] = "20"
	assert_ne(SimWorld.data_error(r, bad), "", "Typ")
	bad = _shop.duplicate(true)
	bad["elves_ranger_8a"]["multi"] = 99
	assert_ne(SimWorld.data_error(r, bad), "")
	bad = _shop.duplicate(true)
	bad["elves_vine_8a"]["aura_slow_permille"] = 1000
	assert_ne(SimWorld.data_error(r, bad), "")
	bad = _shop.duplicate(true)
	bad["elves_ranger_8a"]["kill_bonus_permille"] = -5
	assert_ne(SimWorld.data_error(r, bad), "")
	# Content-Hash deckt die Bedingungen ab
	var h := SimWorld.content_hash_of(r, _shop)
	var s2 := _shop.duplicate(true)
	s2["elves_ranger_6a"]["unlock_wave"] += 1
	assert_ne(SimWorld.content_hash_of(r, s2), h)
	# Wire: der Command traegt nur Pfad/Kachel; ein gesperrtes Upgrade ist ein gueltiger Command (Ablehnung im Sim)
	var c := UpgradeCommand.make(0, 1, 1, CELL, "")
	assert_eq(Wire.decode_commands(Wire.encode_commands([c]), 0, 0).size(), 1)

func test_multishot_hits_extra_targets() -> void:
	var w := _world()
	w.place_building(_shop["humans_crossbow_8a"], Vector2i(5, 2), 0)
	var es: Array[Enemy] = []
	for i in 5:
		es.append(w.spawn_enemy(0, 100000))
	w.step()
	var hit := 0
	for e in es:
		if e.hp < 100000:
			hit += 1
	assert_eq(hit, 1 + int(_shop["humans_crossbow_8a"]["multi"]), "Hauptziel plus multi weitere")

func test_aura_slows_all_in_range_without_firing() -> void:
	var w := _world()
	var d: Dictionary = _shop["elves_vine_8a"]
	assert_true(int(d["aura_slow_permille"]) > 0)
	var t := w.place_building(d, Vector2i(5, 2), 0) as Tower
	t._cd_left = 100000   # schiesst nie: nur die Aura wirkt
	var es: Array[Enemy] = []
	for i in 4:
		es.append(w.spawn_enemy(0, 1000))
	var far := w.spawn_enemy(0, 1000)
	far.cur = Vector2i(25, 25)
	far.nxt = far.cur
	far.x = 25 * Fx.ONE
	far.y = 25 * Fx.ONE
	for i in Tower.AURA_PERIOD + 1:
		w.step()
	for e in es:
		assert_true(e.slow_pm >= d["aura_slow_permille"], "Aura wirkt ohne Schuss")
		assert_eq(e.hp, 1000)
	assert_eq(far.slow_pm, 0, "ausserhalb der Reichweite keine Aura")

func test_soul_harvest_pays_gold_per_kill() -> void:
	var w := _world("undead")
	var d: Dictionary = _shop["undead_reaper_8a"]
	assert_true(int(d["kill_bonus_permille"]) > 0)
	w.place_building(d, Vector2i(5, 2), 0)
	w.director.wave = 30
	var e := w.spawn_enemy(0, 1)
	var before: int = w.golds[0]
	w.step()
	assert_true(not e.alive)
	var base: int = Fx.mulpermille(e.gold, int(SimWorld.faction_in(w.rules, "undead")["kill_gold_permille"]))
	assert_eq(w.golds[0] - before, base + e.gold * int(d["kill_bonus_permille"]) / 1000 + int(d.get("kill_bonus", 0)))

func test_master_towers_are_deterministic() -> void:
	var hashes := []
	for k in 2:
		var w := _world("undead", 1000000, 7)
		for i in 6:
			w.place_building(_shop["undead_ghost_8a" if i % 2 == 0 else "undead_cauldron_8b"], Vector2i(4 + i, 3), 0)
		for i in 400:
			if i % 50 == 0:
				w.spawn_enemy(0, 5000)
			w.step()
		hashes.append(w.state_hash())
	assert_eq(hashes[0], hashes[1])
