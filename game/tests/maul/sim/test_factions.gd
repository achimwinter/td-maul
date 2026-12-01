extends "res://tests/test_case.gd"
## Fraktionen (Paket E, Issue #36): Daten, Zug-Pool je Fraktion, Spezialeffekte, Gold-Faktoren, Hash/Snapshot, Bot.

const FACTIONS := ["elves", "humans", "orcs", "undead"]
const BotScript := preload("res://tools/bot.gd")

var _shop: Dictionary = MazeUtil.shop()

func _pool(w: SimWorld, f: String) -> Array:
	return SimWorld.pool_in(w.rules, f)

# --- Daten ------------------------------------------------------------------------------
func test_four_factions_in_rules() -> void:
	var r := MazeUtil.rules()
	var ids: Array = r["factions"].map(func(f): return f["id"])
	assert_eq(ids, FACTIONS)
	assert_eq(SimWorld.data_error(r, _shop), "")

func test_each_faction_has_required_categories_and_air_tower() -> void:
	var r := MazeUtil.rules()
	for f in r["factions"]:
		var cats := {}
		var both := 0
		for id in f["pool"]:
			var d: Dictionary = _shop[id]
			assert_eq(d["faction"], f["id"], id)
			assert_eq(d["tier"], 1, id)
			cats[d["category"]] = true
			if d["targets"] == "both":
				both += 1
		for c in ["single", "splash", "slow", "special"]:
			assert_true(cats.has(c), "%s: Kategorie %s fehlt" % [f["id"], c])
		assert_true(both >= 1, "%s: mind. ein Turm mit Zielart both" % f["id"])
		assert_true(both < f["pool"].size(), "%s: Boden-only ist der Standard (nicht alle both)" % f["id"])

func test_faction_towers_have_five_tiers_and_are_unique() -> void:
	var types := {}
	var names := {}
	var w := MazeUtil.world()
	for f in FACTIONS:
		for id in _pool(w, f):
			var t: String = _shop[id]["type"]
			assert_true(not types.has(t), "Turmtyp doppelt: " + t)
			types[t] = f
			var cur: String = id
			var tiers := 1
			while w.next_tier_id(cur) != "" or w.next_tier_id(cur, "a") != "":
				cur = w.next_tier_id(cur) if w.next_tier_id(cur) != "" else w.next_tier_id(cur, "a")
				tiers += 1
				assert_eq(_shop[cur]["faction"], f)
			assert_eq(tiers, 8, id)
		for d in _shop.values():
			if d["faction"] == f:
				assert_true(not names.has(d["name"]), "Name doppelt: " + d["name"])
				names[d["name"]] = true

func test_factions_have_different_towers() -> void:
	var w := MazeUtil.world()
	for i in FACTIONS.size():
		for j in range(i + 1, FACTIONS.size()):
			for id in _pool(w, FACTIONS[i]):
				assert_true(not _pool(w, FACTIONS[j]).has(id))

func test_faction_data_validation() -> void:
	var base := MazeUtil.rules()
	var cases := {
		"id": func(r): r["factions"][0]["id"] = "dwarves",
		"doppelt": func(r): r["factions"][1]["id"] = "elves",
		"pool leer": func(r): r["factions"][0]["pool"] = [],
		"pool fremd": func(r): r["factions"][0]["pool"] = ["orcs_axe"],
		"pool stufe 2": func(r): r["factions"][0]["pool"] = ["elves_ranger_2"],
		"pool unbekannt": func(r): r["factions"][0]["pool"] = ["nix"],
		"faktor fehlt": func(r): r["factions"][2].erase("kill_gold_permille"),
		"faktor zu gross": func(r): r["factions"][2]["round_bonus_permille"] = 999999,
		"keine liste": func(r): r["factions"] = "x",
	}
	for k in cases:
		var r := base.duplicate(true)
		cases[k].call(r)
		assert_ne(SimWorld.data_error(r, _shop), "", "muss abgelehnt werden: " + k)
	var s := _shop.duplicate(true)
	s["elves_prism"]["chain_range"] = 0
	assert_ne(SimWorld.data_error(base, s), "", "chain ohne Reichweite")
	s = _shop.duplicate(true)
	s["orcs_totem"]["execute_bonus_permille"] = 0
	assert_ne(SimWorld.data_error(base, s), "", "execute ohne Bonus")
	s = _shop.duplicate(true)
	s["orcs_axe"]["look_tint"] = "rot"
	assert_ne(SimWorld.data_error(base, s), "", "Tint ungueltig")
	s = _shop.duplicate(true)
	s["orcs_axe"]["look_sprite"] = "drache"
	assert_ne(SimWorld.data_error(base, s), "", "Sprite ungueltig")
	s = _shop.duplicate(true)
	s["orcs_axe"]["armor_pierce_permille"] = 5000
	assert_ne(SimWorld.data_error(base, s), "", "Durchschlag ausserhalb")

func test_without_factions_rules_still_valid() -> void:
	var r := MazeUtil.rules()
	r.erase("factions")
	assert_eq(SimWorld.data_error(r, _shop), "")
	var w := SimWorld.new(1)
	assert_true(w.setup(r, _shop))
	assert_true(not w.set_factions([0], ["elves"]), "ohne rules.factions ist keine Fraktion waehlbar")
	assert_true(w.set_factions([0], [""]))

# --- Wahl und Kaufpool -----------------------------------------------------------------------
func test_shop_items_come_from_faction_pool() -> void:
	for f in FACTIONS:
		var w := MazeUtil.world(7)
		assert_true(w.set_factions([0, 1, 2, 3], [f, f, f, f]))
		for p in 4:
			assert_eq(w.faction_of(p), f)
			var items := w.shop_items(p)
			assert_eq(items.size(), 5, "4 Fraktionstuerme + Stein")
			assert_eq(items[4], "stone")
			for c in items.slice(0, 4):
				assert_true(_pool(w, f).has(c), "%s kauft fremden Turm %s" % [f, c])

func test_cannot_buy_other_factions_tower() -> void:
	var w := MazeUtil.world(7)
	w.set_factions([0, 1], ["elves", "orcs"])
	w.submit(BuildCommand.make(0, 0, 0, "orcs_axe", Vector2i(20, 20)))   # Elfen kaufen keine Ork-Tuerme
	w.submit(BuildCommand.make(1, 0, 0, "orcs_axe", Vector2i(21, 20)))
	w.submit(BuildCommand.make(0, 0, 1, "elves_ranger_2", Vector2i(22, 20)))   # Upgrade-Stufen sind nicht kaufbar
	w.step()
	assert_true(w.building_at(Vector2i(20, 20)) == null)
	assert_true(w.building_at(Vector2i(21, 20)) != null)
	assert_true(w.building_at(Vector2i(22, 20)) == null)
	assert_eq(w.try_build(0, "orcs_axe", Vector2i(20, 20), true), "unavailable")

func test_mixed_factions_per_player() -> void:
	var w := MazeUtil.world(5)
	assert_true(w.set_factions([0, 2], ["orcs", "undead"]))
	assert_eq(w.faction_of(0), "orcs")
	assert_eq(w.faction_of(1), "")
	assert_eq(w.faction_of(2), "undead")
	for c in w.shop_items(1).slice(0, 4):
		assert_true(w.rules["shop"]["pool"].has(c), "unbelegter Slot nutzt den neutralen Pool")

func test_set_factions_rejects_invalid_and_changes_nothing() -> void:
	var w := MazeUtil.world(5)
	var h := w.state_hash()
	assert_true(not w.set_factions([0], ["dwarves"]))
	assert_true(not w.set_factions([0, 1], ["elves"]), "Laenge")
	assert_true(not w.set_factions([0, 0], ["elves", "orcs"]), "doppelter Slot")
	assert_true(not w.set_factions([9], ["elves"]), "Slot ausserhalb")
	assert_true(not w.set_factions([0, 1], ["elves", 5]), "Typ")
	assert_true(not w.set_factions(["0"], ["elves"]), "Slot-Typ")
	assert_eq(w.state_hash(), h, "nichts veraendert")
	w.step()
	assert_true(not w.set_factions([0], ["elves"]), "nach dem ersten Tick nicht mehr")

func test_faction_changes_hash_and_is_deterministic() -> void:
	var a := MazeUtil.world(11)
	var b := MazeUtil.world(11)
	a.set_factions([0], ["elves"])
	b.set_factions([0], ["elves"])
	assert_eq(a.state_hash(), b.state_hash())
	var c := MazeUtil.world(11)
	c.set_factions([0], ["orcs"])
	assert_ne(a.state_hash(), c.state_hash())
	# gleiche Haende, nur andere Wahl nach gleichem Pool? -> trotzdem anderer Hash durch die Fraktion selbst
	var d := MazeUtil.world(11)
	assert_ne(d.state_hash(), a.state_hash())

func test_content_hash_covers_faction_data() -> void:
	var r := MazeUtil.rules()
	var h := SimWorld.content_hash_of(r, _shop)
	r["factions"][0]["kill_gold_permille"] += 1
	assert_ne(SimWorld.content_hash_of(r, _shop), h)
	var m := ModeRegistry.default_mode()
	var h2 := m.content_hash(MazeUtil.rules(), _shop)
	var s := _shop.duplicate(true)
	s["elves_ranger"]["damage"] += 1
	assert_ne(m.content_hash(MazeUtil.rules(), s), h2)

# --- Gold -------------------------------------------------------------------------------------
func test_start_gold_bonus() -> void:
	var w := MazeUtil.world(1, 100)
	assert_true(w.set_factions([0, 1], ["orcs", "elves"]))
	assert_eq(w.golds[0], 130)
	assert_eq(w.golds[1], 100)
	assert_true(w.golds[2] == 100)
	var w2 := MazeUtil.world(1, 100)   # Wahl ueberschreiben: Bonus wird ersetzt, nicht addiert
	w2.set_factions([0], ["orcs"])
	w2.set_factions([0], ["undead"])
	assert_eq(w2.golds[0], 100)

func test_kill_gold_factor_per_faction() -> void:
	var w := MazeUtil.world(1)
	w.set_factions([0, 1, 2, 3], ["elves", "humans", "orcs", "undead"])
	w.director.wave = 31   # Kill-Gold waechst mit der Welle: groessere Zahlen, Rundung ohne Einfluss
	var got := {}
	for p in 4:
		var e := w.spawn_enemy(0, 1)
		var before: int = w.golds[p]
		e.take_damage(w, 5, p)
		got[p] = w.golds[p] - before
		var perm: int = SimWorld.faction_in(w.rules, FACTIONS[p])["kill_gold_permille"]
		assert_eq(got[p], e.gold * perm / 1000, FACTIONS[p])
	assert_true(got[1] > got[0] and got[0] > got[3], "Menschen mehr, Untote weniger Kill-Gold")

func test_round_bonus_factor_per_faction() -> void:
	var w := MazeUtil.world(1)
	w.set_factions([0, 1, 2, 3], ["elves", "humans", "orcs", "undead"])
	var g := w.golds.duplicate()
	w.pay_round_bonus(5)
	var b := w.round_bonus(5)
	for p in 4:
		var perm: int = SimWorld.faction_in(w.rules, FACTIONS[p])["round_bonus_permille"]
		assert_eq(w.golds[p] - g[p], b * perm / 1000, FACTIONS[p])

# --- Spezialeffekte -----------------------------------------------------------------------------
func _tower(id: String, dmg := -1) -> Tower:
	var t := Tower.new(_shop[id], Vector2i(5, 2), 0)
	if dmg >= 0:
		t.damage = dmg
	return t

func _enemy(w: SimWorld, hp: int, flying := false) -> Enemy:
	var e := w.spawn_enemy(0, hp)
	e.flying = flying
	return e

func test_armor_pierce() -> void:
	var w := MazeUtil.world()
	var e := _enemy(w, 1000)
	e.armor_permille = 400
	e.take_damage(w, 100, 0, false, 0)
	assert_eq(e.hp, 1000 - 60)
	e.hp = 1000
	e.take_damage(w, 100, 0, false, 500)   # halbe Ruestung: 200
	assert_eq(e.hp, 1000 - 80)
	e.hp = 1000
	e.take_damage(w, 100, 0, false, 1000)   # volle Ruestung ignoriert
	assert_eq(e.hp, 1000 - 100)
	e.hp = 1000
	e.armor_permille = 999
	e.take_damage(w, 1, 0, false, 0)
	assert_eq(e.hp, 999, "mindestens 1 Schaden")

func test_air_bonus_only_vs_flyers() -> void:
	var w := MazeUtil.world()
	var t := _tower("elves_ranger", 100)   # 300 Promille Luftbonus
	assert_eq(t.damage_vs(_enemy(w, 100, true)), 130)
	assert_eq(t.damage_vs(_enemy(w, 100, false)), 100)

func test_execute_bonus_below_threshold() -> void:
	var w := MazeUtil.world()
	var t := _tower("orcs_totem", 100)   # unter 40 % HP: +100 %
	var e := _enemy(w, 1000)
	assert_eq(t.damage_vs(e), 100)
	e.hp = 400
	assert_eq(t.damage_vs(e), 200, "Grenze inklusive")
	e.hp = 401
	assert_eq(t.damage_vs(e), 100)

func test_kill_bonus_gold_only_on_kill() -> void:
	var w := MazeUtil.world()
	assert_true(w.try_build(0, "humans_mercenary", Vector2i(5, 2)) == "", "Bauen")
	var e := _enemy(w, 1)
	var before: int = w.golds[0]
	w.step()
	assert_true(not e.alive)
	assert_eq(w.golds[0] - before, e.gold + 2, "Kill-Gold plus Kopfgeld")
	var e2 := _enemy(w, 100000)
	before = w.golds[0]
	for i in 30:
		w.step()
	assert_true(e2.alive)
	assert_eq(w.golds[0], before, "ohne Kill kein Kopfgeld")

func test_chain_hits_nearest_others_with_falloff() -> void:
	var w := MazeUtil.world()
	assert_true(w.try_build(0, "elves_prism", Vector2i(5, 2)) == "")
	var es: Array[Enemy] = []
	for i in 4:
		es.append(_enemy(w, 1000))
	w.step()
	assert_eq(es[0].hp, 1000 - 6, "Hauptziel (kleinste id)")
	assert_eq(es[1].hp, 1000 - 4, "Kette 1: 70 %")
	assert_eq(es[2].hp, 1000 - 4, "Kette 2")
	assert_eq(es[3].hp, 1000, "nur 2 Kettenziele")

func test_area_poison_applies_to_all_hit() -> void:
	var w := MazeUtil.world()
	assert_true(w.try_build(0, "undead_cauldron", Vector2i(5, 2)) == "")
	var es: Array[Enemy] = []
	for i in 3:
		es.append(_enemy(w, 1000))
	w.step()
	for e in es:
		assert_true(e.hp < 1000 and e.poison_left > 0 and e.poison_dmg == 2, "vergiftet")
		assert_eq(e.poison_owner, 0)

func test_ground_towers_cannot_hit_flyers_both_can() -> void:
	var w := MazeUtil.world()
	assert_true(w.try_build(0, "orcs_axe", Vector2i(5, 2)) == "")
	assert_true(w.try_build(0, "elves_ranger", Vector2i(5, 3)) == "")
	var f := _enemy(w, 1000, true)
	w.step()
	assert_true(f.hp < 1000, "Elfen treffen Flieger")
	var hp := f.hp
	var w2 := MazeUtil.world()
	assert_true(w2.try_build(0, "orcs_axe", Vector2i(5, 2)) == "")
	var f2 := _enemy(w2, 1000, true)
	for i in 20:
		w2.step()
	assert_eq(f2.hp, 1000, "Axt (ground) trifft keine Flieger")
	assert_true(hp < 1000)

func test_slow_tower_both_air_and_ground_defs() -> void:
	assert_eq(_shop["orcs_drum"]["targets"], "both")
	assert_eq(_shop["humans_net"]["targets"], "both", "mindestens zwei Luftziel-Typen je Fraktion")
	assert_eq(_shop["orcs_axe"]["targets"], "ground")

# --- Snapshot ---------------------------------------------------------------------------------
func _play_world(seed_value: int, facs: Array, ticks: int) -> SimWorld:
	var r := MazeUtil.rules()
	var w := SimWorld.new(seed_value)
	w.setup(r, _shop)
	w.set_factions([0, 1, 2, 3], facs)
	var bot := BotScript.new(w, "maze", seed_value + 1)
	while w.tick < ticks and not w.is_over():
		if w.tick % BotScript.DECISION_EVERY == 0:
			bot.decide()
		w.step()
	return w

func test_snapshot_roundtrip_with_factions() -> void:
	var facs := ["elves", "humans", "orcs", "undead"]
	var w := _play_world(21, facs, 2600)
	assert_true(w.buildings.size() > 3, "Szenario hat Tuerme")
	var r := SimWorld.from_dict(bytes_to_var(var_to_bytes(w.to_dict())), w.rules.duplicate(true), _shop)
	assert_true(r != null)
	assert_eq(r.state_hash(), w.state_hash())
	assert_eq(r.factions, w.factions)
	for i in 600:
		w.step()
		r.step()
	assert_eq(r.state_hash(), w.state_hash(), "gleiche Zukunft")

func test_snapshot_rejects_bad_factions() -> void:
	var w := _play_world(21, ["elves", "humans", "orcs", "undead"], 300)
	var rules := w.rules.duplicate(true)
	var d: Dictionary = w.to_dict()
	var bad := d.duplicate(true)
	bad["factions"][0] = "dwarves"
	assert_ne(SimWorld.snapshot_error(bad, _shop, rules), "")
	bad = d.duplicate(true)
	bad["factions"] = ["elves"]
	assert_ne(SimWorld.snapshot_error(bad, _shop, rules), "")
	bad = d.duplicate(true)
	bad["factions"][1] = 7
	assert_ne(SimWorld.snapshot_error(bad, _shop, rules), "")
	bad = d.duplicate(true)
	bad.erase("factions")
	assert_ne(SimWorld.snapshot_error(bad, _shop, rules), "")
	assert_eq(SimWorld.snapshot_error(d, _shop, rules), "")

# --- Bot ---------------------------------------------------------------------------------------
func test_bot_plays_every_faction_deterministically() -> void:
	var r := MazeUtil.rules()
	for f in FACTIONS:
		var a: Dictionary = BotScript.play(r.duplicate(true), _shop, 5, "maze", 3600, {}, f)
		var b: Dictionary = BotScript.play(r.duplicate(true), _shop, 5, "maze", 3600, {}, f)
		assert_eq(a["hash"], b["hash"], f)
		assert_true(a["towers"] > 2, "%s: Bot baut Tuerme" % f)
		assert_true(a["kills"] > 0, "%s: Tuerme toeten" % f)
		assert_true(not a["lost"], f)
	var n: Dictionary = BotScript.play(r.duplicate(true), _shop, 5, "maze", 3600, {}, "")
	var e: Dictionary = BotScript.play(r.duplicate(true), _shop, 5, "maze", 3600, {}, "elves")
	assert_ne(n["hash"], e["hash"])

# --- Look ----------------------------------------------------------------------------------------
func test_tower_look_from_data() -> void:
	for id in _shop:
		var d: Dictionary = _shop[id]
		if d["faction"] == "":
			continue
		assert_true(d.has("look_sprite") and d.has("look_head") and d.has("look_tint"), id)
		assert_eq(TowerLook.sprite_base(d), d["look_art"])
		assert_true(TowerLook.tint(d) != Color.WHITE or d["look_tint"] == "#ffffff")
	assert_eq(TowerLook.sprite_base(_shop["slow"]), "area", "neutrale Tuerme: Tabelle je Typ")
	assert_eq(TowerLook.tint(_shop["slow"]), TowerLook.TINT["slow"])
