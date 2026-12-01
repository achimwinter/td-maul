extends "res://tests/test_case.gd"
## Snapshot/Restore (Resync, ADR-0014), Dedup/Tie-Break in submit, Content-Hash.

var _rules: Dictionary = Registry.load_json("res://data/rogue/rules.json")
var _shop: Dictionary = Registry.load_dir("res://data/rogue/shop")

func _world(seed_value: int) -> RogueSimWorld:
	var w := RogueSimWorld.new(seed_value)
	w.setup(_rules.duplicate(true), _shop)
	return w

func _scripted(w: RogueSimWorld, from: int, to: int) -> void:
	var road: Array = w.map.roads[0]
	var items := ["single", "area", "gold_gen", "exp_gen"]
	for t in range(from, to):
		if t % 60 == 5:
			var k := (t / 60) % 12
			var ri := mini(10 + k * 3, road.size() - 2)
			var cell: Vector2i = road[ri] + Vector2i(1, 0)
			if not w.map.is_buildable(cell):
				cell = road[ri] + Vector2i(-1, 0)
			w.submit(RogueBuyCommand.make(k % 2, t, k, items[k % 4], cell))
		if t % 400 == 100:
			w.submit(RogueChooseLevelUpCommand.make(0, t, 1000 + t, t % 3))
		if t % 500 == 250:
			for e in w.entities:
				if e is RogueBuilding:
					w.submit(RogueUpgradeCommand.make(1, t, 2000 + t, e.id, ["power", "range", "cooldown"][t / 500 % 3]))
					break
		w.step()

func test_snapshot_restore_same_hash_and_future() -> void:
	var w := _world(77)
	_scripted(w, 0, 2500)
	w.submit(RogueBuyCommand.make(0, w.tick + 3, 9999, "single", Vector2i(1, 1)))  # offener Command
	var snap := w.to_dict()
	var r := RogueSimWorld.from_dict(snap.duplicate(true), _rules.duplicate(true), _shop)
	assert_eq(r.state_hash(), w.state_hash(), "Hash direkt nach Restore")
	assert_true(w.entities.size() > 5, "Szenario hat Entities")
	_scripted(w, 2500, 4500)
	_scripted(r, 2500, 4500)
	assert_eq(r.state_hash(), w.state_hash(), "Hash nach weiteren 2000 Ticks")
	assert_eq(r.gold, w.gold)
	assert_eq(r.wave_number(), w.wave_number())

func test_snapshot_survives_wire_encoding() -> void:
	var w := _world(5)
	_scripted(w, 0, 1200)
	var back = bytes_to_var(var_to_bytes(w.to_dict()))
	var r := RogueSimWorld.from_dict(back, _rules.duplicate(true), _shop)
	assert_eq(r.state_hash(), w.state_hash())

func test_hash_covers_pending_and_content() -> void:
	var a := _world(3)
	var b := _world(3)
	assert_eq(a.state_hash(), b.state_hash())
	a.submit(RogueBuyCommand.make(0, 10, 0, "single", Vector2i(1, 1)))
	assert_ne(a.state_hash(), b.state_hash(), "offene Commands im Hash")
	var rules2 := _rules.duplicate(true)
	rules2["start_gold"] += 1
	var c := RogueSimWorld.new(3)
	c.setup(rules2, _shop)
	assert_ne(c.content_hash(), b.content_hash())
	assert_eq(b.content_hash(), RogueSimWorld.content_hash_of(_rules.duplicate(true), _shop))

func test_submit_dedup_and_tiebreak_order() -> void:
	var w := _world(1)
	var c1 := RogueBuyCommand.make(0, 5, 0, "single", Vector2i(2, 2))
	assert_true(w.submit(c1))
	assert_true(not w.submit(RogueBuyCommand.make(0, 5, 0, "single", Vector2i(2, 2))), "Duplikat")
	var x := RogueBuyCommand.make(0, 7, 1, "single", Vector2i(3, 3))
	var y := RogueBuyCommand.make(0, 7, 1, "area", Vector2i(4, 4))  # gleicher Schluessel, anderer Inhalt
	assert_true(RogueSimWorld._command_order(x, y) != RogueSimWorld._command_order(y, x), "totale Ordnung")

# --- Snapshot-Validierung (#107): ungueltiger Inhalt -> null, nie ein Skriptfehler ---

func _snap() -> Dictionary:
	var w := _world(11)
	_scripted(w, 0, 1500)
	w.submit(RogueBuyCommand.make(0, w.tick + 5, 77, "single", Vector2i(1, 1)))
	return w.to_dict()

func _restore(d: Dictionary) -> RogueSimWorld:
	return RogueSimWorld.from_dict(d, _rules.duplicate(true), _shop)

func _first_of(d: Dictionary, kind: String) -> Dictionary:
	for e in d["entities"]:
		if e["kind"] == kind:
			return e
	return {}

func test_from_dict_valid_snapshot_ok() -> void:
	assert_true(_restore(_snap()) != null)

func test_from_dict_rejects_unknown_kind() -> void:
	var d := _snap()
	d["entities"][1]["kind"] = "foo"
	assert_eq(_restore(d), null)

func test_from_dict_rejects_unknown_def() -> void:
	var d := _snap()
	_first_of(d, "tower")["def"] = "gibts_nicht"
	assert_eq(_restore(d), null)
	d = _snap()
	_first_of(d, "tower")["def"] = "gold_gen"   # falsche Art fuer die Definition
	assert_eq(_restore(d), null)

func test_from_dict_rejects_bad_road_and_missing_field() -> void:
	var d := _snap()
	var en := _first_of(d, "enemy")
	assert_true(not en.is_empty(), "Szenario hat Gegner")
	en["road"] = -1
	assert_eq(_restore(d), null)
	en["road"] = 99
	assert_eq(_restore(d), null)
	en["road"] = 0
	en.erase("hp")
	assert_eq(_restore(d), null)

func test_from_dict_rejects_invalid_pending_command() -> void:
	var d := _snap()
	var t = d["pending"].keys()[0]
	d["pending"][t][0]["cx"] = 999999
	assert_eq(_restore(d), null)
	d = _snap()
	t = d["pending"].keys()[0]
	d["pending"][t].append({"t": "gibts_nicht", "p": 0, "k": 1, "s": 1})
	assert_eq(_restore(d), null)

# --- Karte und RogueEnemy.road im State-Hash (#112) ---

func test_hash_covers_map() -> void:
	var a := _world(3)
	var b := _world(3)
	assert_eq(a.state_hash(), b.state_hash())
	b.map._fingerprint = 0   # Cache invalidieren (nur im Test)
	b.map.roads[1][5] += Vector2i(1, 0)   # abweichende Strasse
	assert_ne(a.state_hash(), b.state_hash(), "abweichende Strasse faellt auf")
	var c := _world(3)
	c.map.base += Vector2i(1, 0)
	assert_ne(a.state_hash(), c.state_hash(), "abweichende Basis faellt auf")

func test_hash_covers_enemy_road_and_resync_detects_it() -> void:
	var w := _world(11)
	_scripted(w, 0, 1500)
	var h0 := w.state_hash()
	var snap := w.to_dict()
	var en := {}
	for e in snap["entities"]:   # Gegner, dessen idx auch auf der anderen Strasse gueltig ist
		if e["kind"] == "enemy" and e["idx"] <= w.map.roads[(e["road"] + 1) % w.map.roads.size()].size() - 2:
			en = e
			break
	assert_true(not en.is_empty())
	en["road"] = (en["road"] + 1) % w.map.roads.size()   # gueltig, aber andere Strasse
	var r := _restore(snap)
	assert_true(r != null)
	assert_ne(r.state_hash(), h0, "Resync mit falscher Enemy.road wird am Hash erkannt")
	assert_eq(_restore(w.to_dict()).state_hash(), h0)

func test_from_dict_rejects_garbage_top_level() -> void:
	var d := _snap()
	d["rng"] = {"seed": 1}
	assert_eq(_restore(d), null)
	d = _snap()
	d["pending_choices"] = [["a", "b"]]
	assert_eq(_restore(d), null)
	d = _snap()
	d.erase("tick")
	assert_eq(_restore(d), null)

# --- Wertebereiche und Verweise (#142): manipulierte Snapshots werden sauber abgelehnt ---

func test_from_dict_rejects_enemy_idx_out_of_road() -> void:
	var d := _snap()
	var en := _first_of(d, "enemy")
	for bad in [99999, -1]:
		en["idx"] = bad
		assert_eq(_restore(d), null, "idx %d" % bad)
	d = _snap()
	en = _first_of(d, "enemy")
	en["sub"] = 5000
	assert_eq(_restore(d), null)
	en["sub"] = -1
	assert_eq(_restore(d), null)
	d = _snap()
	_first_of(d, "enemy")["rem"] = 20
	assert_eq(_restore(d), null)

func test_from_dict_rejects_bad_director_queue() -> void:
	var d := _snap()
	var dir := _first_of(d, "wave_director")
	dir["queue"].append([d["tick"] + 5, 77, 1000])
	assert_eq(_restore(d), null)
	d = _snap()
	dir = _first_of(d, "wave_director")
	dir["queue"].append([d["tick"] + 5, -1, 1000])
	assert_eq(_restore(d), null)
	d = _snap()
	d["entities"].append(_first_of(d, "wave_director").duplicate(true))   # zweiter Director
	assert_eq(_restore(d), null)

func test_from_dict_rejects_unknown_pending_choice_ids() -> void:
	var d := _snap()
	d["pending_choices"] = [["x", "y", "z"]]
	assert_eq(_restore(d), null)
	d["pending_choices"] = [[_rules["levelup"]["options"][0]["id"], "y", "z"]]
	assert_eq(_restore(d), null)
	var ids: Array = _rules["levelup"]["options"].map(func(o): return o["id"])
	d["pending_choices"] = [ids.slice(0, 3)]
	assert_true(_restore(d) != null, "bekannte ids sind gueltig")

func test_from_dict_rejects_out_of_range_values() -> void:
	var cases := [["gold", -1], ["gold", 1 << 41], ["tick", -5], ["level", 0], ["next_id", 0], ["exp_needed", -3]]
	for c in cases:
		var d := _snap()
		d[c[0]] = c[1]
		assert_eq(_restore(d), null, "%s=%d" % [c[0], c[1]])
	var d := _snap()
	d["buy_counts"]["gibts_nicht"] = 1
	assert_eq(_restore(d), null)
	d = _snap()
	d["prices"]["single"] = "viel"
	assert_eq(_restore(d), null)
	d = _snap()
	d["dmg_bonus"]["single"] = 1 << 30
	assert_eq(_restore(d), null)
	d = _snap()
	d["rng"]["state"]["levelup"] = "x"
	assert_eq(_restore(d), null)

func test_from_dict_rejects_bad_entities() -> void:
	var d := _snap()
	_first_of(d, "tower")["level"] = 1 << 40   # wuerde riesige Preistabelle bauen
	assert_eq(_restore(d), null)
	d = _snap()
	_first_of(d, "tower")["cx"] = 5000
	assert_eq(_restore(d), null)
	d = _snap()
	var t := _first_of(d, "tower")
	d["entities"].append(t.duplicate(true))   # doppelte id
	assert_eq(_restore(d), null)
	d = _snap()
	var t2 := _first_of(d, "tower").duplicate(true)
	t2["id"] = d["next_id"] - 1 + 5
	d["next_id"] += 10
	d["entities"].append(t2)   # gleiche Kachel wie ein anderer Turm
	assert_eq(_restore(d), null)
	d = _snap()
	d["pending"][d["pending"].keys()[0]][0]["k"] = 1   # Command-Tick passt nicht zum Schluessel
	assert_eq(_restore(d), null)

func test_snapshot_survives_play_after_validation() -> void:
	# Gueltiger Snapshot (mit Gegnern) -> weiterspielen ohne Skriptfehler, gleicher Hash wie das Original.
	var w := _world(11)
	_scripted(w, 0, 1500)
	var r := _restore(w.to_dict())
	assert_true(r != null)
	w.run(300)
	r.run(300)
	assert_eq(r.state_hash(), w.state_hash())
