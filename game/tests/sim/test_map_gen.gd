extends "res://tests/test_case.gd"

const DIRS := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]

func _gen(seed_value: int, w := 40, h := 40, roads := 4, margin := 6) -> MapDef:
	return MapDef.generate(RngStreams.new(seed_value), w, h, roads, margin)

func _is_edge(c: Vector2i, w: int, h: int) -> bool:
	return c.x == 0 or c.y == 0 or c.x == w - 1 or c.y == h - 1

func test_properties_over_many_seeds() -> void:
	for s in 40:
		var m := _gen(s)
		assert_eq(m.roads.size(), 4, "seed %d" % s)
		var owner := {}  # Kachel -> Straßenindex (ohne Basis)
		for i in m.roads.size():
			var road: Array = m.roads[i]
			assert_true(_is_edge(road[0], 40, 40), "Start am Rand, seed %d" % s)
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
		assert_true(m.base.x >= 6 and m.base.x <= 33 and m.base.y >= 6 and m.base.y <= 33)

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
