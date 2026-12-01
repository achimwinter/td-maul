extends "res://tests/test_case.gd"
## Raster/Indizes der RogueSimWorld (#39): gleiche Ergebnisse wie eine Brute-Force-Suche, id-Gleichstand, Aufräumen.

func _world(seed_value := 3) -> RogueSimWorld:
	var r: Dictionary = Registry.load_json("res://data/rogue/rules.json")
	r["map"]["width"] = 40
	r["map"]["height"] = 40
	r["map"]["margin"] = 6
	r["wave"]["first_tick"] = 100000
	var w := RogueSimWorld.new(seed_value)
	w.setup(r, Registry.load_dir("res://data/rogue/shop"))
	return w

func _brute_nearest(w: RogueSimWorld, x: int, y: int, radius: int) -> RogueEnemy:
	var best: RogueEnemy = null
	var best_d2 := radius * radius + 1
	for e in w.entities:   # id aufsteigend
		if e is RogueEnemy and e.alive:
			var d2: int = (e.x - x) * (e.x - x) + (e.y - y) * (e.y - y)
			if d2 < best_d2:
				best_d2 = d2
				best = e
	return best

func test_grid_matches_bruteforce() -> void:
	var w := _world()
	for i in 60:
		var e := w.spawn_enemy(i % 4, 100)
		e.set_road_index(1 + (i * 7) % (e.road.size() - 3))
	w._build_grid()
	var rng := RngStreams.new(99)
	for q in 200:
		var x := rng.range_int("q", 40000)
		var y := rng.range_int("q", 40000)
		var rad := rng.range_int("q", 9000)
		var a := w.nearest_enemy(x, y, rad)
		var b := _brute_nearest(w, x, y, rad)
		assert_true(a == b, "Abfrage %d: Raster %s vs Brute-Force %s" % [q, str(a.id if a else 0), str(b.id if b else 0)])
		var n := 0
		for e in w.entities:
			if e is RogueEnemy and (e.x - x) * (e.x - x) + (e.y - y) * (e.y - y) <= rad * rad:
				n += 1
		assert_eq(w.enemies_in_radius(x, y, rad).size(), n)

func test_tie_goes_to_smallest_id() -> void:
	var w := _world()
	var a := w.spawn_enemy(0, 100)
	var b := w.spawn_enemy(1, 100)
	a.x = 10000; a.y = 10000
	b.x = 12000; b.y = 10000   # liegt in einer anderen Rasterzelle (Zellkante bei 12000)
	w._build_grid()
	assert_eq(w.nearest_enemy(11000, 10000, 3000).id, a.id)
	# Gleicher Abstand, Gegner mit kleinerer id steht in der später durchlaufenen Zelle
	var c := w.spawn_enemy(0, 100)
	c.x = 8000; c.y = 10000
	w._build_grid()
	assert_eq(w.nearest_enemy(10000, 10000, 5000).id, a.id)   # a selbst, Abstand 0
	assert_eq(w.nearest_enemy(9000, 10000, 5000).id, a.id)    # a und c gleich weit (1000) => kleinere id

func test_dead_entities_are_compacted_and_indexed() -> void:
	var w := _world()
	var a := w.spawn_enemy(0, 1)
	var b := w.spawn_enemy(0, 100)
	assert_eq(w.get_entity(a.id), a)
	a.take_damage(w, 5)
	w.step()
	assert_eq(w.get_entity(a.id), null)
	assert_eq(w.get_entity(b.id), b)
	assert_eq(w.enemy_count(), 1)
	assert_true(not w.entities.has(a))

func test_wave_queue_is_trimmed() -> void:
	var r: Dictionary = Registry.load_json("res://data/rogue/rules.json")
	r["map"]["width"] = 40
	r["map"]["height"] = 40
	r["map"]["margin"] = 6
	r["wave"]["first_tick"] = 0
	r["wave"]["interval_ticks"] = 100
	r["base_hp"] = 1000000
	var w := RogueSimWorld.new(1)
	w.setup(r, Registry.load_dir("res://data/rogue/shop"))
	w.run(3000)
	assert_true(w.director._queue.size() < 200, "Queue %d" % w.director._queue.size())
	assert_true(w.director._spawned > 100)
