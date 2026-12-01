extends "res://tests/test_case.gd"
## Snapshot/Restore (Resync, ADR-0014), Dedup/Tie-Break in submit, Content-Hash.

var _rules: Dictionary = Registry.load_json("res://data/maul/rules.json")
var _shop: Dictionary = Registry.load_dir("res://data/maul/shop")

func _world(seed_value: int) -> SimWorld:
	var w := SimWorld.new(seed_value)
	w.setup(_rules.duplicate(true), _shop)
	return w

func _scripted(w: SimWorld, from: int, to: int) -> void:
	for t in range(from, to):
		if t % 60 == 5:
			var k := (t / 60) % 14
			var cell := Vector2i(8 + (k * 5) % 24, 8 + (k * 7) % 24)
			var pl := k % 2
			var item: String = w.hands[pl][0] if not w.hands[pl].is_empty() else "stone"
			w.submit(BuildCommand.make(pl, t, k, item, cell))
			if w.hands[pl].size() <= 2 and not w.drawn[pl].is_empty():   # Zug-Mechanik: auch behalten
				var kb := w.get_entity(w.drawn[pl][0]) as Building
				w.submit(KeepCommand.make(pl, t, 5000 + k, kb.cell))
		if t % 700 == 650:
			var cell := Vector2i(8 + (((t / 700) * 5) % 14 * 5) % 24, 8 + (((t / 700) * 5) % 14 * 7) % 24)
			w.submit(SellCommand.make(((t / 700) * 5) % 14 % 2, t, 2000 + t, cell))
		w.step()

func test_snapshot_restore_same_hash_and_future() -> void:
	var w := _world(77)
	_scripted(w, 0, 1700)
	w.submit(BuildCommand.make(0, w.tick + 3, 9999, "single", Vector2i(1, 1)))  # offener Command
	var snap := w.to_dict()
	var r := SimWorld.from_dict(snap.duplicate(true), _rules.duplicate(true), _shop)
	assert_eq(r.state_hash(), w.state_hash(), "Hash direkt nach Restore")
	assert_true(w.entities.size() > 5, "Szenario hat Entities")
	assert_true(w.enemy_count() > 0, "Szenario hat Gegner")
	assert_eq(r.map.path_cells(), w.map.path_cells(), "Flowfields aus Seed + Tuermen rekonstruiert")
	_scripted(w, 1700, 4000)
	_scripted(r, 1700, 4000)
	assert_eq(r.state_hash(), w.state_hash(), "Hash nach weiteren 2000 Ticks")
	assert_eq(r.golds, w.golds)
	assert_eq(r.wave_number(), w.wave_number())
	assert_eq(r.lives, w.lives)

func test_snapshot_survives_wire_encoding() -> void:
	var w := _world(5)
	_scripted(w, 0, 1500)
	var back = bytes_to_var(var_to_bytes(w.to_dict()))
	var r := SimWorld.from_dict(back, _rules.duplicate(true), _shop)
	assert_eq(r.state_hash(), w.state_hash())

func test_hash_covers_gold_lives_pending_and_content() -> void:
	var a := _world(3)
	var b := _world(3)
	assert_eq(a.state_hash(), b.state_hash())
	a.submit(BuildCommand.make(0, 10, 0, "single", Vector2i(1, 1)))
	assert_ne(a.state_hash(), b.state_hash(), "offene Commands im Hash")
	var c := _world(3)
	c.golds[2] += 1
	assert_ne(c.state_hash(), b.state_hash(), "Gold je Spieler im Hash")
	c = _world(3)
	c.lives -= 1
	assert_ne(c.state_hash(), b.state_hash(), "Leben im Hash")
	var rules2 := _rules.duplicate(true)
	rules2["start_gold"] += 1
	c = SimWorld.new(3)
	c.setup(rules2, _shop)
	assert_ne(c.content_hash(), b.content_hash())
	assert_eq(SimWorld.content_hash_of(_rules, _shop), SimWorld.content_hash_of(_rules.duplicate(true), _shop))

func test_hash_covers_towers_cells_and_enemy_path_state() -> void:
	var a := _world(3)
	var b := _world(3)
	a.try_build(0, "single", Vector2i(20, 20))
	b.try_build(0, "single", Vector2i(21, 20))
	assert_ne(a.state_hash(), b.state_hash(), "Turmposition im Hash")
	var e1 := a.spawn_enemy(0, 10)
	var h := a.state_hash()
	e1.leg = 1
	assert_ne(a.state_hash(), h, "Teilstrecke im Hash")

func test_hash_covers_map() -> void:
	var a := _world(3)
	var b := _world(3)
	b.map.checkpoints[0] += Vector2i(1, 0)
	b.map._fingerprint = 0
	assert_ne(a.state_hash(), b.state_hash(), "abweichender Checkpoint faellt auf")

func test_submit_dedup_and_tiebreak_order() -> void:
	var w := _world(1)
	assert_true(w.submit(BuildCommand.make(0, 5, 0, "single", Vector2i(2, 2))))
	assert_true(not w.submit(BuildCommand.make(0, 5, 0, "single", Vector2i(2, 2))), "Duplikat")
	var x := BuildCommand.make(0, 7, 1, "single", Vector2i(3, 3))
	var y := BuildCommand.make(0, 7, 1, "area", Vector2i(4, 4))  # gleicher Schluessel, anderer Inhalt
	assert_true(SimWorld._command_order(x, y) != SimWorld._command_order(y, x), "totale Ordnung")

# --- Snapshot-Validierung (#107): ungueltiger Inhalt -> null, nie ein Skriptfehler ---

func _snap() -> Dictionary:
	var w := _world(11)
	_scripted(w, 0, 1500)
	w.submit(BuildCommand.make(0, w.tick + 5, 77, "single", Vector2i(1, 1)))
	return w.to_dict()

func _restore(d: Dictionary) -> SimWorld:
	return SimWorld.from_dict(d, _rules.duplicate(true), _shop)

func _first_of(d: Dictionary, kind: String) -> Dictionary:
	for e in d["entities"]:
		if e["kind"] == kind:
			return e
	return {}

func test_from_dict_valid_snapshot_ok() -> void:
	var r := _restore(_snap())
	assert_true(r != null)
	assert_true(r.map.path_exists())

func test_from_dict_rejects_unknown_kind() -> void:
	var d := _snap()
	d["entities"][1]["kind"] = "foo"
	assert_eq(_restore(d), null)
	d = _snap()
	d["entities"][1]["kind"] = "utility"   # gibt es nicht mehr
	assert_eq(_restore(d), null)

func test_from_dict_rejects_unknown_def() -> void:
	var d := _snap()
	_first_of(d, "tower")["def"] = "gibts_nicht"
	assert_eq(_restore(d), null)

func test_from_dict_rejects_bad_enemy_fields() -> void:
	var d := _snap()
	var en := _first_of(d, "enemy")
	assert_true(not en.is_empty(), "Szenario hat Gegner")
	for kv in [["ti", -1], ["ti", 99], ["leg", 9], ["leg", -1], ["cx", -1], ["cx", 400], ["nx", 400], ["sub", 5000], ["sub", -1], ["rem", 20]]:
		d = _snap()
		_first_of(d, "enemy")[kv[0]] = kv[1]
		assert_eq(_restore(d), null, "%s=%d" % kv)
	d = _snap()
	_first_of(d, "enemy").erase("hp")
	assert_eq(_restore(d), null)
	d = _snap()
	en = _first_of(d, "enemy")
	en["nx"] = en["cx"] + 5   # keine Nachbarkachel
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
	d = _snap()
	d["pending"][d["pending"].keys()[0]][0]["k"] = 1   # Command-Tick passt nicht zum Schluessel
	assert_eq(_restore(d), null)

func test_from_dict_rejects_garbage_top_level() -> void:
	var d := _snap()
	d["rng"] = {"seed": 1}
	assert_eq(_restore(d), null)
	d = _snap()
	d.erase("tick")
	assert_eq(_restore(d), null)
	d = _snap()
	d["golds"] = []
	assert_eq(_restore(d), null)

func test_from_dict_rejects_bad_director() -> void:
	var d := _snap()
	var dir := _first_of(d, "wave_director")
	dir["queue"].append([d["tick"] + 5, 77, 1000])
	assert_eq(_restore(d), null)
	d = _snap()
	dir = _first_of(d, "wave_director")
	dir["queue"].append([d["tick"] + 5, -1, 1000])
	assert_eq(_restore(d), null)
	d = _snap()
	_first_of(d, "wave_director")["phase"] = 2
	assert_eq(_restore(d), null)
	d = _snap()
	d["entities"].append(_first_of(d, "wave_director").duplicate(true))   # zweiter Director
	assert_eq(_restore(d), null)

func test_from_dict_rejects_out_of_range_values() -> void:
	var cases := [["kills", -1], ["tick", -5], ["next_id", 0], ["lives", 1 << 41]]
	for c in cases:
		var d := _snap()
		d[c[0]] = c[1]
		assert_eq(_restore(d), null, "%s=%d" % [c[0], c[1]])
	var d := _snap()
	d["golds"][0] = -1
	assert_eq(_restore(d), null)
	d = _snap()
	d["golds"].append(5)   # falsche Spielerzahl
	assert_eq(_restore(d), null)
	d = _snap()
	d["rng"]["state"]["mapgen"] = "x"
	assert_eq(_restore(d), null)

func test_from_dict_rejects_bad_towers() -> void:
	var d := _snap()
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
	var zone := _first_of(d, "tower")
	zone["cx"] = 2   # Spawn-Zone
	zone["cy"] = 2
	assert_eq(_restore(d), null)

func _tower_dict(d: Dictionary, cell: Vector2i) -> Dictionary:
	var t := _first_of(d, "tower").duplicate(true)
	t["id"] = d["next_id"]
	d["next_id"] += 1
	t["cx"] = cell.x
	t["cy"] = cell.y
	return t

func test_from_dict_rejects_blocked_path() -> void:
	# Ring aus Tuermen um den Spawn (alle 11 Kacheln): kein Weg mehr (#5)
	var d := _snap()
	var w := _world(11)
	var s := w.map.spawn
	var r: int = w.map.zone_radius + 1
	for y in range(0, s.y + r + 1):
		for x in range(0, s.x + r + 1):
			if maxi(absi(x - s.x), absi(y - s.y)) == r:
				var c := Vector2i(x, y)
				var taken := false
				for e in d["entities"]:
					if e["kind"] == "tower" and e["cx"] == x and e["cy"] == y:
						taken = true
				if not taken:
					d["entities"].append(_tower_dict(d, c))
	assert_eq(_restore(d), null, "Snapshot ohne Weg wird abgelehnt")

func test_from_dict_rejects_enemy_on_tower_or_blocked_field() -> void:
	var d := _snap()
	var en := _first_of(d, "enemy")
	var tw := _first_of(d, "tower")
	en["cx"] = tw["cx"]
	en["cy"] = tw["cy"]
	en["nx"] = tw["cx"]
	en["ny"] = tw["cy"]
	assert_eq(_restore(d), null, "Gegner auf Turmkachel")
	d = _snap()
	en = _first_of(d, "enemy")
	tw = _first_of(d, "tower")
	en["nx"] = tw["cx"]   # nxt auf Turm (Nachbarschaft: nur wenn benachbart; sonst schon durch Nachbarschaftspruefung)
	en["ny"] = tw["cy"]
	en["cx"] = tw["cx"] + 1
	en["cy"] = tw["cy"]
	assert_eq(_restore(d), null, "naechste Kachel ist ein Turm")

func test_from_dict_rejects_tower_values_not_matching_shop() -> void:
	for f in ["damage", "range", "radius", "cooldown"]:
		var d := _snap()
		_first_of(d, "tower")[f] += 1
		assert_eq(_restore(d), null, "Turmwert %s weicht vom Shop ab" % f)

func test_snapshot_survives_play_after_validation() -> void:
	var w := _world(11)
	_scripted(w, 0, 1500)
	var r := _restore(w.to_dict())
	assert_true(r != null)
	w.run(300)
	r.run(300)
	assert_eq(r.state_hash(), w.state_hash())

func test_restore_after_sell_matches() -> void:
	var w := _world(8)
	w.try_build(0, "single", Vector2i(20, 20))
	w.try_build(0, "single", Vector2i(21, 20))
	w.try_sell(0, Vector2i(20, 20))
	w.step()
	var r := _restore(w.to_dict())
	assert_eq(r.state_hash(), w.state_hash())
	assert_true(r.try_build(0, "single", Vector2i(20, 20)) == "")
