extends "res://tests/test_case.gd"

const DIRS := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]

func _gen(seed_value: int, w := 40, h := 40, roads := 4, margin := 6) -> RogueMapDef:
	return RogueMapDef.generate(RngStreams.new(seed_value), w, h, roads, margin)

func _is_edge(c: Vector2i, w: int, h: int) -> bool:
	return c.x == 0 or c.y == 0 or c.x == w - 1 or c.y == h - 1

func test_properties_over_many_seeds() -> void:
	for s in 40:
		_check_map(_gen(s), 40, 40, 6, s)

func _check_map(m: RogueMapDef, w: int, h: int, margin: int, s: int) -> void:
	assert_eq(m.roads.size(), 4, "seed %d" % s)
	var owner := {}  # Kachel -> Straßenindex (ohne Basis)
	for i in m.roads.size():
		var road: Array = m.roads[i]
		assert_true(_is_edge(road[0], w, h), "Start am Rand, seed %d" % s)
		assert_eq(road[road.size() - 1], m.base)
		for k in road.size() - 1:
			var c: Vector2i = road[k]
			assert_true(m.in_bounds(c))
			assert_true(not owner.has(c), "Straßen überschneiden sich, seed %d" % s)
			owner[c] = i
			if k > 0:  # 4-zusammenhängend
				var d: Vector2i = c - road[k - 1]
				assert_eq(absi(d.x) + absi(d.y), 1)
	# Straßen nie seitlich benachbart (außer an der Basis)
	for c in owner:
		for d in DIRS:
			var n: Vector2i = c + d
			if owner.has(n) and owner[n] != owner[c]:
				assert_true(false, "Straßen benachbart bei %s, seed %d" % [str(c), s])
	assert_true(m.base.x >= margin and m.base.x <= w - 1 - margin and m.base.y >= margin and m.base.y <= h - 1 - margin)

## #40: Eigenschaften auch auf der Spielkartengröße und über viele Seeds, mit Zeit-Obergrenze je Karte.
func test_properties_100x100_many_seeds() -> void:
	var worst := 0
	for s in 25:
		var t0 := Time.get_ticks_msec()
		var m := _gen(1000 + s, 100, 100, 4, 12)
		worst = maxi(worst, Time.get_ticks_msec() - t0)
		assert_true(not m.is_fallback, "seed %d: Zufallskarte" % s)
		_check_map(m, 100, 100, 12, s)
	assert_true(worst < 4000, "langsamste Karte %d ms" % worst)

## #40: Heap-Schluessel brach bei > 65535 Zellen (300x300 = 90000).
func test_large_map_over_65535_cells() -> void:
	var m := _gen(11, 300, 300, 4, 20)
	assert_true(not m.is_fallback)
	_check_map(m, 300, 300, 20, 11)

## #40: Fehlschlag ist kein Crash: Fallback-Karte erfuellt dieselben Eigenschaften.
func test_fallback_map_is_valid() -> void:
	for size in [[40, 40], [41, 37], [100, 100]]:
		var g := RogueMapGen.fallback(size[0], size[1], 4)
		var m := RogueMapDef.new()
		m.width = size[0]
		m.height = size[1]
		m.base = g["base"]
		m.roads = g["roads"]
		for i in m.roads.size():
			for c in m.roads[i]:
				if c != m.base:
					m._road_cells[c] = i
		_check_map(m, size[0], size[1], 1, 0)

func test_invalid_parameters_do_not_crash() -> void:
	var m := RogueMapDef.generate(RngStreams.new(1), 3, 3, 9, 50)   # zu klein, zu viele Strassen, absurder Rand
	assert_true(m != null and m.roads.size() >= 1)
	var m2 := RogueMapDef.generate(RngStreams.new(1), 40, 40, 4, 99)  # Rand groesser als die Karte
	assert_eq(m2.roads.size(), 4)

func test_generation_is_deterministic() -> void:
	var a := RogueMapDef.generate(RngStreams.new(8), 40, 40, 4, 6)
	var b := _gen(8)
	assert_eq(a.roads, b.roads)
	assert_eq(a.fingerprint(), b.fingerprint())

func test_fallback_is_not_silent_in_simworld() -> void:
	## #113: Fallback-Karte setzt is_fallback und loest im ersten Tick das Event "map_fallback" aus.
	var rules: Dictionary = Registry.load_json("res://data/rogue/rules.json")
	var shop: Dictionary = Registry.load_dir("res://data/rogue/shop")
	var w := RogueSimWorld.new(1)
	w.setup(rules, shop)
	w.step()
	assert_true(not w.map.is_fallback)
	assert_true(not w.events.any(func(e): return e["type"] == "map_fallback"))
	var f := RogueSimWorld.new(1)
	f.setup(rules.duplicate(true), shop)
	f.map = RogueMapDef.from_gen(RogueMapGen.fallback(100, 100, 4))
	assert_true(f.map.is_fallback)
	f.step()
	assert_true(f.events.any(func(e): return e["type"] == "map_fallback"))
	f.step()
	assert_true(not f.events.any(func(e): return e["type"] == "map_fallback"), "nur im ersten Tick")

func test_default_size_100() -> void:
	var m := _gen(1, 100, 100, 4, 12)
	assert_eq(m.width, 100)
	assert_eq(m.roads.size(), 4)
	assert_true(m.base.x >= 12 and m.base.x <= 87)

func test_same_seed_same_map() -> void:
	var a := _gen(5)
	var b := _gen(5)
	assert_eq(a.base, b.base)
	assert_eq(a.roads, b.roads)

func test_different_seed_different_map() -> void:
	assert_ne(_gen(1).roads, _gen(2).roads)

func test_buildable() -> void:
	var m := _gen(3)
	assert_true(not m.is_buildable(m.base))
	assert_true(not m.is_buildable(m.roads[0][3]))
	assert_true(not m.is_buildable(Vector2i(-1, 0)))
