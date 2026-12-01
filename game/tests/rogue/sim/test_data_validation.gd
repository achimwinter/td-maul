extends "res://tests/test_case.gd"
## Daten-Validierung: alle game/data/*.json laden, Pflichtfelder, Typen, Wertebereiche.

const RULES_INT_FIELDS := {
	"map": ["width", "height", "roads", "margin"],
	"wave": ["first_tick", "interval_ticks", "spawn_gap_ticks", "enemies_base", "extra_every_waves", "hp0", "hp_growth_permille"],
	"enemy": ["gold", "exp", "damage", "speed"],
	"upgrades": ["power_permille", "cooldown_permille", "range_permille", "min_cooldown"],
	"levels": ["exp_base", "exp_growth_permille"],
}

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
	_all_json("res://data/rogue", files)
	assert_true(files.size() >= 5, "mind. rules + 4 Shop-Dateien")
	for p in files:
		var d = Registry.load_json(p)
		assert_true(d is Dictionary, "%s nicht ladbar" % p)
		if d is Dictionary:
			assert_true(d.has("id") and d["id"] is String, "%s ohne id" % p)

func test_no_floats_in_data() -> void:
	## Sim ist ganzzahlig (ADR-0008): nach Normalisierung darf kein float uebrig bleiben.
	var files := []
	_all_json("res://data/rogue", files)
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
	var r: Dictionary = Registry.load_json("res://data/rogue/rules.json")
	for sec in RULES_INT_FIELDS:
		assert_true(r.has(sec) and r[sec] is Dictionary, "Abschnitt %s fehlt" % sec)
		if not r.has(sec):
			continue
		for f in RULES_INT_FIELDS[sec]:
			assert_true(r[sec].has(f) and typeof(r[sec][f]) == TYPE_INT, "%s.%s fehlt/kein int" % [sec, f])
			if r[sec].has(f):
				assert_true(r[sec][f] >= 0, "%s.%s negativ" % [sec, f])
	assert_true(typeof(r["start_gold"]) == TYPE_INT and r["start_gold"] >= 0)
	assert_true(typeof(r["base_hp"]) == TYPE_INT and r["base_hp"] > 0)
	assert_eq(r["map"]["width"], 100)
	assert_eq(r["map"]["height"], 100)
	assert_true(r["map"]["roads"] >= 1 and r["map"]["roads"] <= 4, "Strassen 1..4")
	assert_true(r["map"]["margin"] * 2 < r["map"]["width"])
	assert_true(r["wave"]["interval_ticks"] > 0 and r["wave"]["extra_every_waves"] >= 0, "Division durch 0 (extra_every_waves 0 = konstante Gegnerzahl, Kernidee)")
	assert_true(r["wave"]["spawn_gap_ticks"] > 0)
	assert_true(r["wave"]["hp0"] > 0)
	assert_true(r["wave"]["hp_growth_permille"] >= 1000, "HP darf nicht schrumpfen")
	assert_true(r["enemy"]["speed"] > 0 and r["enemy"]["speed"] % RogueSimWorld.TICKS_PER_SECOND == 0, "Speed muss durch Tickrate teilbar sein")
	assert_true(r["upgrades"]["power_permille"] >= 1000 and r["upgrades"]["range_permille"] >= 1000)
	assert_true(r["upgrades"]["cooldown_permille"] > 0 and r["upgrades"]["cooldown_permille"] <= 1000)
	assert_true(r["upgrades"]["min_cooldown"] >= 1, "Cooldown 0 waere unendlich schnell")
	assert_true(r["levels"]["exp_base"] > 0 and r["levels"]["exp_growth_permille"] >= 1000, "exp_needed muss > 0 bleiben (Endlosschleife)")

func test_shop_definitions() -> void:
	var shop: Dictionary = Registry.load_dir("res://data/rogue/shop")
	var rules: Dictionary = Registry.load_json("res://data/rogue/rules.json")
	assert_true(shop.size() >= 4)
	for id in shop:
		var d: Dictionary = shop[id]
		for f in ["cost", "cost_growth_permille", "cooldown", "upgrade_cost", "upgrade_growth_permille"]:
			assert_true(typeof(d.get(f)) == TYPE_INT, "%s.%s fehlt/kein int" % [id, f])
		assert_true(d["cost"] > 0, "%s: cost > 0" % id)
		assert_true(d["upgrade_cost"] > 0, "%s: upgrade_cost > 0" % id)
		assert_true(d["cost_growth_permille"] >= 1000 and d["upgrade_growth_permille"] >= 1000, "%s: Preise duerfen nicht fallen" % id)
		assert_true(d["cooldown"] >= rules["upgrades"]["min_cooldown"], "%s: cooldown < min_cooldown" % id)
		assert_true(d["kind"] in ["tower", "utility"], "%s: kind" % id)
		if d["kind"] == "tower":
			assert_true(d["mode"] in ["single", "area"], "%s: mode" % id)
			for f in ["damage", "range", "radius"]:
				assert_true(typeof(d.get(f)) == TYPE_INT and d[f] >= 0, "%s.%s" % [id, f])
			assert_true(d["damage"] > 0 and d["range"] > 0)
			if d["mode"] == "area":
				assert_true(d["radius"] > 0, "%s: area ohne radius" % id)
			assert_true(rules != null)
		else:
			assert_true(d["produces"] in ["gold", "exp"], "%s: produces" % id)
			assert_true(typeof(d.get("amount")) == TYPE_INT and d["amount"] > 0, "%s: amount" % id)

func test_shop_id_matches_filename() -> void:
	var dir := DirAccess.open("res://data/rogue/shop")
	for f in dir.get_files():
		if f.ends_with(".json"):
			var d: Dictionary = Registry.load_json("res://data/rogue/shop/" + f)
			assert_eq(d["id"], f.get_basename(), f)

func test_levelup_options_have_config() -> void:
	var r: Dictionary = Registry.load_json("res://data/rogue/rules.json")
	var opts: Array = r["levelup"]["options"]
	assert_true(opts.size() >= 3, "mind. 3 Optionen fuer eine 3er-Wahl")
	var ids := {}
	for o in opts:
		assert_true(not ids.has(o["id"]), "doppelte Option %s" % o["id"])
		ids[o["id"]] = true
		assert_true(o["effect"] in ["exp_per_sec", "gold_per_sec", "damage"], "Effekt %s" % o["id"])
		assert_true(typeof(o["amount"]) == TYPE_INT and o["amount"] > 0 and o["divisor"] >= 1, o["id"])
		assert_true(o["text"] is String and "{v}" in o["text"], "Text %s" % o["id"])
		if o["effect"] == "damage":
			assert_true(o.has("mode"), "damage ohne mode: %s" % o["id"])

func test_tower_modes_have_shop_entry() -> void:
	## Jeder Level-up-Schadensmodus braucht einen passenden Turm im Shop.
	var shop: Dictionary = Registry.load_dir("res://data/rogue/shop")
	var modes := {}
	for id in shop:
		if shop[id]["kind"] == "tower":
			modes[shop[id]["mode"]] = true
	assert_true(modes.has("single") and modes.has("area"))

func test_data_has_overflow_safe_upper_bounds() -> void:
	## Promille < 2^22, Betraege <= 2^40 (Fx.mulpermille-Vorbedingung, #109)
	var r: Dictionary = Registry.load_json("res://data/rogue/rules.json")
	var shop: Dictionary = Registry.load_dir("res://data/rogue/shop")
	assert_eq(RogueSimWorld.data_error(r, shop), "")

func test_data_error_rejects_overflowing_values() -> void:
	var r: Dictionary = Registry.load_json("res://data/rogue/rules.json")
	var shop: Dictionary = Registry.load_dir("res://data/rogue/shop")
	var bad := r.duplicate(true)
	bad["wave"]["hp_growth_permille"] = 8388608   # 2^23: mulpermille laeuft ueber
	assert_true(RogueSimWorld.data_error(bad, shop) != "")
	bad = r.duplicate(true)
	bad["wave"]["hp0"] = Fx.SAT + 1
	assert_true(RogueSimWorld.data_error(bad, shop) != "")
	bad = r.duplicate(true)
	bad["levelup"]["options"][2]["amount"] = Fx.PERMILLE_MAX
	assert_true(RogueSimWorld.data_error(bad, shop) != "")
	var bad_shop := shop.duplicate(true)
	bad_shop["single"]["cost_growth_permille"] = 1 << 30
	assert_true(RogueSimWorld.data_error(r, bad_shop) != "")
	bad_shop = shop.duplicate(true)
	bad_shop["single"]["range"] = RogueBuilding.RANGE_CAP + 1
	assert_true(RogueSimWorld.data_error(r, bad_shop) != "")
