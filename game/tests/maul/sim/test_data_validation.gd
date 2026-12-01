extends "res://tests/test_case.gd"
## Daten-Validierung: alle game/data/*.json laden, Pflichtfelder, Typen, Wertebereiche.

func _all_json(dir_path: String, out: Array) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for f in dir.get_files():
		if f.ends_with(".json"):
			out.append(dir_path.path_join(f))
	for d in dir.get_directories():
		_all_json(dir_path.path_join(d), out)

func test_all_json_files_parse() -> void:
	var files := []
	_all_json("res://data/maul", files)
	assert_true(files.size() >= 3, "mind. rules + 2 Turm-Dateien")
	for p in files:
		var d = Registry.load_json(p)
		assert_true(d is Dictionary, "%s nicht ladbar" % p)
		if d is Dictionary:
			assert_true(d.has("id") and d["id"] is String, "%s ohne id" % p)

func test_no_floats_in_data() -> void:
	## Sim ist ganzzahlig (ADR-0008): nach Normalisierung darf kein float uebrig bleiben.
	var files := []
	_all_json("res://data/maul", files)
	for p in files:
		assert_true(_float_free(Registry.load_json(p)), "%s enthaelt Fliesskommawerte" % p)

func _float_free(v) -> bool:
	if v is float:
		return false
	if v is Array:
		for x in v:
			if not _float_free(x):
				return false
	if v is Dictionary:
		for k in v:
			if not _float_free(v[k]):
				return false
	return true

func test_rules_fields_and_ranges() -> void:
	var r: Dictionary = Registry.load_json("res://data/maul/rules.json")
	for f in ["players", "start_gold", "lives", "sell_permille"]:
		assert_true(typeof(r.get(f)) == TYPE_INT and r[f] >= 0, "%s fehlt/kein int" % f)
	assert_true(r["players"] >= 1 and r["players"] <= 16)
	assert_true(r["lives"] > 0)
	assert_eq(r["lives"], 30)
	assert_true(r["sell_permille"] >= 0 and r["sell_permille"] <= 1000)
	assert_true(r["map"]["width"] >= 24 and r["map"]["width"] <= 28, "kleine Karte 24-28")
	assert_true(r["map"]["height"] >= 24 and r["map"]["height"] <= 28)
	assert_eq(r["map"]["checkpoint_regions"].size(), 3, "3 Checkpoints")
	assert_true(r["map"]["spawn"][0] < 10 and r["map"]["spawn"][1] < 10, "Spawn links oben")
	assert_true(r["map"]["goal"][0] > r["map"]["width"] - 10 and r["map"]["goal"][1] > r["map"]["height"] - 10, "Ziel rechts unten")
	var w: Dictionary = r["wave"]
	assert_true(w["first_build_ticks"] > 0 and w["build_ticks"] > 0 and w["spawn_gap_ticks"] > 0 and w["hp0"] > 0)
	assert_true(w["hp_growth_permille"] > 1000, "HP waechst exponentiell")
	assert_eq(w["boss_every"], 10)
	assert_true(w["win_wave"] >= 1)

func test_enemy_types() -> void:
	var r: Dictionary = Registry.load_json("res://data/maul/rules.json")
	var ids := {}
	for t in r["enemy_types"]:
		ids[t["id"]] = true
		assert_true(t["speed"] > 0 and t["count"] > 0 and t["hp_permille"] > 0 and t["gold"] >= 0, t["id"])
		assert_true(t["armor_permille"] >= 0 and t["armor_permille"] < 1000, t["id"])
		assert_true(t["damage"] >= 1, t["id"])
	for need in ["normal", "fast", "heavy", "armored", "swarm", "air", "boss"]:
		assert_true(ids.has(need), "Typ %s fehlt" % need)
	for c in r["wave"]["cycle"]:
		assert_true(ids.has(c), "cycle: %s" % c)
	assert_true(ids.has(r["wave"]["boss_type"]))

func test_shop_definitions() -> void:
	var shop: Dictionary = Registry.load_dir("res://data/maul/shop")
	assert_true(shop.size() >= 2)
	for id in shop:
		var d: Dictionary = shop[id]
		for f in ["cost", "cooldown", "damage", "range", "radius"]:
			assert_true(typeof(d.get(f)) == TYPE_INT and d[f] >= 0, "%s.%s fehlt/kein int" % [id, f])
		assert_eq(d["kind"], "tower")
		assert_true(d["mode"] in ["single", "area", "slow", "poison", "stone"], "%s: mode" % id)
		assert_true(d["cost"] > 0 and d["cooldown"] >= 1, id)
		if d["mode"] != "stone":
			assert_true(d["damage"] > 0 and d["range"] > 0, id)
		if d["mode"] == "area":
			assert_true(d["radius"] > 0, "%s: area ohne radius" % id)

func test_shop_id_matches_filename() -> void:
	var dir := DirAccess.open("res://data/maul/shop")
	for f in dir.get_files():
		if f.ends_with(".json"):
			var d: Dictionary = Registry.load_json("res://data/maul/shop/" + f)
			assert_eq(d["id"], f.get_basename(), f)

func test_data_has_overflow_safe_upper_bounds() -> void:
	var r: Dictionary = Registry.load_json("res://data/maul/rules.json")
	var shop: Dictionary = Registry.load_dir("res://data/maul/shop")
	assert_eq(SimWorld.data_error(r, shop), "")

func test_data_error_rejects_bad_values() -> void:
	var r: Dictionary = Registry.load_json("res://data/maul/rules.json")
	var shop: Dictionary = Registry.load_dir("res://data/maul/shop")
	var bad := r.duplicate(true)
	bad["wave"]["hp_growth_permille"] = 8388608   # 2^23: mulpermille laeuft ueber
	assert_true(SimWorld.data_error(bad, shop) != "")
	bad = r.duplicate(true)
	bad["wave"]["hp0"] = Fx.SAT + 1
	assert_true(SimWorld.data_error(bad, shop) != "")
	bad = r.duplicate(true)
	bad["enemy_types"][0]["hp_permille"] = Fx.PERMILLE_MAX
	assert_true(SimWorld.data_error(bad, shop) != "")
	bad = r.duplicate(true)
	bad["enemy_types"][0]["armor_permille"] = 1000
	assert_true(SimWorld.data_error(bad, shop) != "")
	bad = r.duplicate(true)
	bad["wave"]["cycle"] = ["gibts_nicht"]
	assert_true(SimWorld.data_error(bad, shop) != "")
	bad = r.duplicate(true)
	bad["map"]["checkpoint_regions"][0] = [0, 0, 99, 99]
	assert_true(SimWorld.data_error(bad, shop) != "")
	bad = r.duplicate(true)
	bad["map"]["spawn"] = [40, 3]
	assert_true(SimWorld.data_error(bad, shop) != "")
	bad = r.duplicate(true)
	bad["players"] = 0
	assert_true(SimWorld.data_error(bad, shop) != "")
	bad = r.duplicate(true)
	bad.erase("lives")
	assert_true(SimWorld.data_error(bad, shop) != "")
	var bad_shop := shop.duplicate(true)
	bad_shop["single"]["range"] = Building.RANGE_CAP + 1
	assert_true(SimWorld.data_error(r, bad_shop) != "")
	bad_shop = shop.duplicate(true)
	bad_shop["single"]["kind"] = "utility"
	assert_true(SimWorld.data_error(r, bad_shop) != "")

func test_air_needs_anti_air_tower_in_pool() -> void:
	var r: Dictionary = Registry.load_json("res://data/maul/rules.json")
	var shop: Dictionary = Registry.load_dir("res://data/maul/shop")
	assert_true(int(r["wave"].get("air_every", 0)) > 0, "Daten haben Luft")
	var bad_shop := shop.duplicate(true)
	for id in r["shop"]["pool"]:
		bad_shop[id]["targets"] = "ground"
	assert_true(SimWorld.data_error(r, bad_shop) != "", "Pool ohne targets=both")
	var no_air := r.duplicate(true)
	no_air["wave"]["air_every"] = 0
	assert_eq(SimWorld.data_error(no_air, bad_shop), "", "ohne Luft kein both-Turm noetig")

func test_every_faction_has_two_anti_air_types() -> void:
	var r: Dictionary = Registry.load_json("res://data/maul/rules.json")
	var shop: Dictionary = Registry.load_dir("res://data/maul/shop")
	for f in r["factions"]:
		var cats := {}
		for id in f["pool"]:
			if shop[id].get("targets", "ground") == "both":
				cats[shop[id]["category"]] = true
		assert_true(cats.size() >= 2, "%s: mindestens zwei Flugabwehr-Kategorien" % f["id"])
		# Validierung lehnt eine Fraktion mit nur einem Luftziel-Typ ab
		var bad := shop.duplicate(true)
		var keep := ""
		for id in f["pool"]:
			if bad[id].get("targets", "ground") == "both":
				if keep == "":
					keep = id
				else:
					for t in [1, 2, 3]:
						bad[id if t == 1 else "%s_%d" % [id, t]]["targets"] = "ground"
		assert_true(SimWorld.data_error(r, bad) != "", "%s: nur ein Luftziel-Typ" % f["id"])

func test_upgrade_chain_data() -> void:
	var shop: Dictionary = Registry.load_dir("res://data/maul/shop")
	for id in shop:
		var d: Dictionary = shop[id]
		assert_eq(d["buyable"], d["tier"] == 1, "%s: nur Stufe 1 kaufbar" % id)
		if d["tier"] > 1:
			var prev: Dictionary = {}
			for o in shop.values():
				if o["type"] == d["type"] and o["tier"] == d["tier"] - 1:
					prev = o
			assert_true(not prev.is_empty(), "%s: Vorstufe fehlt" % id)
			if d["mode"] != "stone":
				assert_true(d["cooldown"] < prev["cooldown"] or d["damage"] > prev["damage"], "%s: Upgrade muss spuerbar sein" % id)
		if d["faction"] != "" and d["tier"] == 3:   # Stufe 3: schneller Schuss (Cooldown hoechstens 3/5 von Stufe 1)
			var t1: Dictionary = shop[d["type"]]
			assert_true(d["cooldown"] * 5 <= t1["cooldown"] * 4 or d["mode"] == "area", "%s: Stufe 3 nicht schnell genug" % id)
	# Bad shop: Stufe 2 ohne Stufe 1 / kaufbare Upgrade-Stufe
	var r: Dictionary = Registry.load_json("res://data/maul/rules.json")
	var bad := shop.duplicate(true)
	bad["single_2"]["buyable"] = true
	assert_true(SimWorld.data_error(r, bad) != "")
	bad = shop.duplicate(true)
	bad.erase("single")
	r["shop"]["pool"] = ["area", "slow", "poison"]
	assert_true(SimWorld.data_error(r, bad) != "", "Vorstufe fehlt")

func test_kill_gold_and_round_bonus_never_overflow() -> void:
	var w := MazeUtil.world()
	w.rules["economy"]["kill_gold_growth_permille"] = 100000
	for n in [0, 1, 1 << 20, 1 << 30, 1 << 40]:
		var g := w.kill_gold(Fx.SAT, n)
		assert_true(g >= 0 and g <= Fx.SAT, "n=%d" % n)
	assert_eq(w.kill_gold(Fx.SAT, 1 << 30), Fx.SAT)
	assert_eq(w.kill_gold(100, 0), 100)
	w.rules["economy"]["round_bonus_per_wave"] = 1 << 30
	w.rules["economy"]["round_bonus_base"] = 1 << 30
	var b := w.round_bonus(1 << 40)
	assert_true(b >= 0 and b <= Fx.SAT)
