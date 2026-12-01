extends "res://tests/test_case.gd"

func _world(seed_value := 1) -> RogueSimWorld:
	var r: Dictionary = Registry.load_json("res://data/rogue/rules.json")
	r["map"]["width"] = 40
	r["map"]["height"] = 40
	r["map"]["margin"] = 6
	r["wave"]["first_tick"] = 100000
	var w := RogueSimWorld.new(seed_value)
	w.setup(r, Registry.load_dir("res://data/rogue/shop"))
	return w

func _tower(w: RogueSimWorld, item := "single", at := Vector2i(2, 2)) -> RogueBuilding:
	w.gold = 1000
	w.submit(RogueBuyCommand.make(0, w.tick, 0, item, at))
	w.step()
	return w.building_at(at)

func _up(w: RogueSimWorld, b: RogueBuilding, stat: String, seq := 0) -> void:
	w.submit(RogueUpgradeCommand.make(0, w.tick, seq, b.id, stat))

func test_upgrade_power_and_price_growth() -> void:
	var w := _world()
	var t := _tower(w) as RogueTower
	var g := w.gold
	_up(w, t, "power")
	w.step()
	assert_eq(t.damage, 6)
	assert_eq(w.gold, g - 15)
	_up(w, t, "power")
	w.step()
	assert_eq(w.gold, g - 15 - 19)   # 15 * 1.3 = 19
	assert_eq(t.level, 2)

func test_upgrade_cooldown_and_range() -> void:
	var w := _world()
	var t := _tower(w) as RogueTower
	_up(w, t, "cooldown", 0)
	_up(w, t, "range", 1)
	w.step()
	assert_eq(t.cooldown, 9)
	assert_eq(t.range_fx, 4400)

func test_cooldown_has_minimum() -> void:
	var w := _world()
	var t := _tower(w) as RogueTower
	for i in 20:
		_up(w, t, "cooldown", i)
	w.step()
	assert_eq(t.cooldown, 2)
	assert_eq(t.level, 8)   # nur erfolgreiche Upgrades zählen

func test_utility_upgrades() -> void:
	var w := _world()
	var u := _tower(w, "gold_gen") as RogueUtility
	_up(w, u, "power", 0)
	_up(w, u, "range", 1)    # nicht möglich => kein Abzug
	var g := w.gold
	w.step()
	assert_eq(u.amount, 3)
	assert_eq(g - w.gold, 20 + 0 + 0)
	assert_eq(u.level, 1)

func test_upgrade_needs_gold() -> void:
	var w := _world()
	var t := _tower(w) as RogueTower
	w.gold = 3
	_up(w, t, "power")
	w.step()
	assert_eq(t.damage, 5)
	assert_eq(w.gold, 3)

func test_level_up_creates_three_distinct_options() -> void:
	var w := _world()
	w.exp = 10
	w.step()
	assert_eq(w.level, 2)
	assert_eq(w.exp, 0)
	var lv: Dictionary = w.rules["levels"]
	assert_eq(w.exp_needed, int(lv["exp_base"]) * int(lv["exp_growth_permille"]) / 1000)
	assert_eq(w.pending_choices.size(), 1)
	var opts: Array = w.pending_choices[0]
	assert_eq(opts.size(), 3)
	assert_eq(opts.size(), {opts[0]: 1, opts[1]: 1, opts[2]: 1}.size())

## Schadensbonus (Promille) der Option aus den Daten (amount ist bei divisor 10 in Promille)
func _dmg_amount(w: RogueSimWorld, id: String) -> int:
	return int(w.levelup_option(id)["amount"])

func test_choose_each_option_effect() -> void:
	var w := _world()
	w.pending_choices.append(["exp_per_sec", "gold_per_sec", "dmg_single"])
	w.pending_choices.append(["dmg_area", "gold_per_sec", "exp_per_sec"])
	w.submit(RogueChooseLevelUpCommand.make(0, w.tick, 0, 0))
	w.step()
	assert_eq(w.exp_per_sec, w.rules["levelup"]["options"][0]["amount"])
	w.submit(RogueChooseLevelUpCommand.make(0, w.tick, 0, 0))
	w.step()
	assert_eq(w.damage_permille("area"), 1000 + _dmg_amount(w, "dmg_area"))
	assert_eq(w.pending_choices.size(), 0)
	w.submit(RogueChooseLevelUpCommand.make(0, w.tick, 0, 0))  # nichts offen => ignoriert
	w.step()

func test_passive_income_per_second() -> void:
	var w := _world()
	w.gold_per_sec = 3
	w.exp_per_sec = 2
	var g := w.gold
	w.run(RogueSimWorld.TICKS_PER_SECOND * 2 + 1)
	assert_eq(w.gold, g + 3 * 2)

func test_damage_bonus_applies() -> void:
	var w := _world()
	var spot := Vector2i(-1, -1)
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if w.can_build_at(w.map.roads[0][6] + d):
			spot = w.map.roads[0][6] + d
			break
	_tower(w, "single", spot)
	w.dmg_bonus["single"] = 1000   # +100 %
	var e := w.spawn_enemy(0, 100)
	e.set_road_index(6)
	w.step()
	assert_eq(e.hp, 90)

func test_levelup_options_deterministic() -> void:
	var a := _world(5)
	var b := _world(5)
	a.exp = 100; b.exp = 100
	a.step(); b.step()
	assert_eq(a.pending_choices, b.pending_choices)

## Regression #38: Preise saturieren, Upgrade-Preis ist gecacht/inkrementell, price_of liest nur.
func test_prices_saturate_and_upgrade_price_is_cached() -> void:
	var w := _world()
	var t := _tower(w) as RogueTower
	t.level = 5000
	var p := w.upgrade_price(t)
	assert_true(p > 0 and p <= Fx.SAT, "upgrade price %d" % p)
	assert_eq(w.upgrade_price(t), p)
	for i in 600:
		w.record_purchase("single")
	assert_eq(w.price_of("single"), Fx.SAT)
	w.exp_needed = Fx.SAT - 5
	w.exp = Fx.SAT
	w.step()
	assert_true(w.exp_needed > 0 and w.exp_needed <= Fx.SAT)

func test_price_of_does_not_mutate() -> void:
	var w := _world()
	var h := w.state_hash()
	assert_eq(w.price_of("area"), 40)
	assert_eq(w._prices.size(), 0)
	assert_eq(w.state_hash(), h)

## #41: Vorschau == tatsaechliches Ergebnis (HUD dupliziert keine Formeln mehr).
func test_preview_matches_apply() -> void:
	var w := _world()
	var cfg: Dictionary = w.rules["upgrades"]
	for item in ["single", "area", "gold_gen"]:
		var b := _tower(w, item, Vector2i(2 + w.buildings.size(), 2))
		for stat in ["power", "range", "cooldown"]:
			for i in 12:
				var p := b.preview_upgrade(stat, cfg)
				var before := [b.cooldown, b.level]
				var ok := b.apply_upgrade(stat, cfg)
				assert_eq(ok, p["ok"], "%s %s" % [item, stat])
				if ok:
					var v: int = b.cooldown if stat == "cooldown" else (b.get("range_fx") if stat == "range" else (b.get("damage") if item != "gold_gen" else b.get("amount")))
					assert_eq(v, p["to"], "%s %s" % [item, stat])
					assert_eq(b.level, before[1] + 1)

func test_data_driven_shop_and_levelup() -> void:
	var w := _world()
	assert_eq(w.shop_order(), ["single", "area", "gold_gen", "exp_gen"] as Array[String])
	assert_eq(w.shop_name("single"), "Einzelturm")
	assert_eq(w.levelup_value("dmg_single"), _dmg_amount(w, "dmg_single") / 10)
	assert_eq(w.levelup_option("gold_per_sec")["effect"], "gold_per_sec")
	w.pending_choices = [["dmg_area", "gold_per_sec", "exp_per_sec"]]
	assert_true(w.choose_levelup(0))
	assert_eq(w.damage_permille("area"), 1000 + _dmg_amount(w, "dmg_area"))

func test_next_wave_tick() -> void:
	var w := _world()
	var first: int = w.rules["wave"]["first_tick"]
	assert_eq(w.next_wave_tick(), first)
	w.director.wave = 3
	assert_eq(w.next_wave_tick(), first + 3 * int(w.rules["wave"]["interval_ticks"]))

func test_damage_bonus_saturates_with_extreme_levelup_values() -> void:
	# Regression #144: amount 4 Mio (laut data_error gueltig) darf mulpermille nicht ueberlaufen lassen.
	var r: Dictionary = Registry.load_json("res://data/rogue/rules.json")
	r["map"]["width"] = 40
	r["map"]["height"] = 40
	r["map"]["margin"] = 6
	r["wave"]["first_tick"] = 100000
	for o in r["levelup"]["options"]:
		if o["id"] == "dmg_single":
			o["amount"] = 4000000
	var shop: Dictionary = Registry.load_dir("res://data/rogue/shop")
	assert_eq(RogueSimWorld.data_error(r, shop), "")
	var w := RogueSimWorld.new(1)
	w.setup(r, shop)
	for i in 5:
		w.pending_choices.append(["dmg_single", "dmg_area", "exp_per_sec"])
		assert_true(w.choose_levelup(0))
	assert_eq(w.dmg_bonus["single"], RogueSimWorld.DMG_BONUS_MAX)
	assert_true(w.damage_permille("single") < (1 << 23))
	var spot := Vector2i(-1, -1)
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if w.can_build_at(w.map.roads[0][6] + d):
			spot = w.map.roads[0][6] + d
			break
	var t := _tower(w, "single", spot) as RogueTower
	t.damage = Fx.SAT   # maximaler Turmschaden
	var e := w.spawn_enemy(0, Fx.SAT)
	e.set_road_index(6)
	w.step()
	assert_true(e.hp < Fx.SAT, "Gegner nimmt Schaden statt zu heilen: hp=%d" % e.hp)
	assert_true(e.hp <= 0 or not e.alive)

func test_levelup_income_saturates() -> void:
	var w := _world()
	w.gold_per_sec = Fx.SAT - 1
	w.pending_choices.append(["gold_per_sec", "exp_per_sec", "dmg_single"])
	w.choose_levelup(0)
	assert_eq(w.gold_per_sec, Fx.SAT)

func _road_tower(w: RogueSimWorld) -> RogueTower:
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if w.can_build_at(w.map.roads[0][6] + d):
			return _tower(w, "single", w.map.roads[0][6] + d) as RogueTower
	return null

func _shoot(w: RogueSimWorld, t: RogueTower) -> int:
	var e := w.spawn_enemy(0, 1000000)
	e.set_road_index(6)
	w._build_grid()
	t._cd_left = 0
	t.step(w)
	var done := 1000000 - e.hp
	e.alive = false
	w.entities.erase(e)
	return done

## S1: Level-up-Bonus geht ueber den Rest-Akkumulator nicht verloren (Basisschaden 5, +12 % = 5,6 im Mittel).
func test_damage_bonus_remainder_is_lossless() -> void:
	var w := _world()
	var t := _road_tower(w)
	w.dmg_bonus["single"] = 120
	var total := 0
	for i in 25:
		total += _shoot(w, t)
	assert_eq(total, 140)
	assert_eq(t.dmg_rem, 0)

func test_damage_remainder_in_hash_and_snapshot() -> void:
	var w := _world()
	var t := _road_tower(w)
	w.dmg_bonus["single"] = 120
	_shoot(w, t)
	assert_eq(t.dmg_rem, 600)
	var h := w.state_hash()
	t.dmg_rem = 0
	assert_true(w.state_hash() != h, "Rest im Hash")
	t.dmg_rem = 600
	var r := RogueSimWorld.from_dict(w.to_dict().duplicate(true), w.rules, w.shop_defs)
	assert_true(r != null)
	assert_eq(r.state_hash(), w.state_hash(), "Hash nach Restore")
	assert_eq((r.building_at(t.cell) as RogueTower).dmg_rem, 600)
	for bad in [-1, 1000]:
		var d := w.to_dict()
		for ed in d["entities"]:
			if ed["kind"] == "tower":
				ed["dmg_rem"] = bad
		assert_true(RogueSimWorld.snapshot_error(d, w.shop_defs, w.rules) != "")
	var d2 := w.to_dict()
	for ed in d2["entities"]:
		if ed["kind"] == "tower":
			ed.erase("dmg_rem")
	assert_true(RogueSimWorld.snapshot_error(d2, w.shop_defs, w.rules) != "")
