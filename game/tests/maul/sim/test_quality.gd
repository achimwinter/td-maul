extends "res://tests/test_case.gd"
## Wintermaul-Deltas (D5) und Qualitaets-Invarianten: Schadensart/Ruestung, Turm-Metadaten, Gold nie negativ,
## Belohnung nie doppelt, Gegner sterben/kommen nur einmal an, nichts haengt fest, Reichweite/Zielart, Wellenreihenfolge.

func _idx(w: SimWorld, id: String) -> int:
	for i in w.rules["enemy_types"].size():
		if w.rules["enemy_types"][i]["id"] == id:
			return i
	return -1

func test_heavy_type_has_many_hp_and_is_slow() -> void:
	var w := MazeUtil.world()
	var t: Array = w.rules["enemy_types"]
	var h: Dictionary = t[_idx(w, "heavy")]
	assert_true(h["hp_permille"] > t[0]["hp_permille"] * 2)
	assert_true(h["speed"] < t[0]["speed"])

func test_armor_applies_to_physical_not_magic() -> void:
	var w := MazeUtil.world()
	var a := w.spawn_enemy(_idx(w, "armored"), 1000)
	a.take_damage(w, 100, 0)
	assert_eq(a.hp, 1000 - 100 * (1000 - a.armor_permille) / 1000, "physisch: Ruestung wirkt")
	var b := w.spawn_enemy(_idx(w, "armored"), 1000)
	b.take_damage(w, 100, 0, true)
	assert_eq(b.hp, 1000 - 100, "magisch ignoriert Ruestung")
	var c := w.spawn_enemy(_idx(w, "armored"), 1000)
	c.take_damage(w, 1, 0, true)
	assert_eq(c.hp, 999, "mindestens 1")

func test_poison_is_magic() -> void:
	var w := MazeUtil.world()
	var e := w.spawn_enemy(_idx(w, "armored"), 1000)
	e.apply_poison(10, 20, 0)
	var hp0 := e.hp
	for i in 10:
		e.step(w)
	assert_eq(hp0 - e.hp, 10, "Gift voll, trotz Ruestung")

func test_tower_metadata_in_data() -> void:
	var shop := MazeUtil.shop()
	var cats := {}
	for id in shop:
		var d: Dictionary = shop[id]
		if d["mode"] == "stone":
			continue
		assert_true(d["damage_type"] in ["physical", "magic"], id)
		assert_true(d["category"] in ["single", "splash", "slow", "special"], id)
		assert_true(d.has("faction") and d["faction"] in ["", "elves", "humans", "orcs", "undead"], id)
		assert_true(d["targets"] in ["ground", "both"], id)
		cats[d["category"]] = true
	assert_eq(cats.size(), 4, "alle vier Kategorien vorhanden")
	# kein Turm bekaempft alles effizient: kein Turm mit Flaechenschaden UND Luftziel UND physisch hohem Schaden
	for id in shop:
		var d: Dictionary = shop[id]
		if d["mode"] != "stone" and d.get("path", "") == "":   # Ausnahme: Spezialpfade duerfen Flaechenturm + Luftziel ab Stufe 4 (ADR-0023)
			assert_true(not (d["radius"] > 0 and d["targets"] == "both"), "%s: Flaeche trifft nur Boden" % id)

func test_tower_metadata_validated() -> void:
	var s := MazeUtil.shop()
	s["single"]["damage_type"] = "fire"
	assert_ne(SimWorld.data_error(MazeUtil.rules(), s), "")
	s = MazeUtil.shop()
	s["single"]["faction"] = "fire"
	assert_ne(SimWorld.data_error(MazeUtil.rules(), s), "")
	s = MazeUtil.shop()
	s["single"]["faction"] = "elves"
	assert_eq(SimWorld.data_error(MazeUtil.rules(), s), "")
	s = MazeUtil.shop()
	s["single"]["category"] = "x"
	assert_ne(SimWorld.data_error(MazeUtil.rules(), s), "")

func test_dead_enemy_pays_and_dies_only_once() -> void:
	var w := MazeUtil.world()
	var e := w.spawn_enemy(0, 5)
	var g := w.golds[0]
	e.take_damage(w, 1000, 0)
	e.take_damage(w, 1000, 0)
	e.take_damage(w, 1000, 1)
	assert_eq(w.golds[0] - g, e.gold, "Belohnung genau einmal")
	assert_eq(w.golds[1], 100000)
	assert_eq(w.kills, 1)

func test_tower_attacks_only_in_range() -> void:
	var w := MazeUtil.world(1)
	var e := w.spawn_enemy(0, 100000)
	var far := Vector2i(30, 30)
	assert_eq(w.try_build(0, "single", far), "")
	w.run(10)
	assert_eq(e.hp, 100000, "Gegner ausser Reichweite bleibt unberuehrt")
	var t: Tower = w.building_at(far)
	assert_true(t.range_fx > 0)

func test_invariants_over_bot_game() -> void:
	var r := MazeUtil.game_rules()
	r["wave"]["first_build_ticks"] = 100
	r["wave"]["build_ticks"] = 100
	r["lives"] = 1000000
	var w := SimWorld.new(21)
	assert_true(w.setup(r, MazeUtil.shop()))
	var bot := TdBot.new(w, "maze", 5)
	var died := {}
	var arrived := {}
	var last := {}   # id -> [x, y, still]
	var order: Array[String] = []
	var ticks := 20 * 60 * 4
	for i in ticks:
		if w.tick % 10 == 0:
			bot.decide()
		w.step()
		for g in w.golds:
			assert_true(g >= 0, "Gold nie negativ")
		for ev in w.events:
			if ev["type"] == "enemy_died":
				assert_true(not died.has(ev["id"]) and not arrived.has(ev["id"]), "Gegner stirbt nur einmal")
				died[ev["id"]] = true
			elif ev["type"] == "enemy_reached_goal":
				assert_true(not died.has(ev["id"]) and not arrived.has(ev["id"]), "Gegner erreicht das Ziel nur einmal")
				arrived[ev["id"]] = true
			elif ev["type"] == "wave_started":
				order.append(ev["enemy_type"])
		for e in w.enemies:
			if not e.alive:
				continue
			var l: Array = last.get(e.id, [e.x, e.y, 0])
			l[2] = int(l[2]) + 1 if (l[0] == e.x and l[1] == e.y) else 0
			l[0] = e.x
			l[1] = e.y
			last[e.id] = l
			assert_true(l[2] < 100, "Gegner %d haengt fest (%s)" % [e.id, e.type_id])
	assert_eq(w.kills, died.size(), "Kills = gestorbene Gegner")
	assert_true(order.size() >= 3)
	for n in order.size():
		assert_eq(order[n], w.rules["enemy_types"][w.director.type_for_wave(n)]["id"], "Welle %d in richtiger Reihenfolge" % (n + 1))

func test_fired_targets_are_in_range() -> void:
	var w := MazeUtil.world(2)
	for k in 6:
		var c := MazeUtil.cell_near_path(w, k)
		if c.x >= 0:
			w.try_build(0, ["single", "area", "slow", "poison"][k % 4], c)
	for i in 8:
		w.spawn_enemy(0, 1000000)
		w.run(25)
	var shots := 0
	for i in 200:
		w.step()
		for id in w.fired:
			var t := w.get_entity(id) as Tower
			var dx := t.last_target.x - t.x
			var dy := t.last_target.y - t.y
			assert_true(dx * dx + dy * dy <= t.range_fx * t.range_fx, "Ziel liegt in Reichweite")
			shots += 1
	assert_true(shots > 0)
