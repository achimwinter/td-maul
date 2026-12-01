extends "res://tests/test_case.gd"
## Natuerliche Felsen (PO-Wunsch): seed-deterministisch, unbebaubar, unueberquerbar, Weg existiert immer.

func _game_world(seed_value: int) -> SimWorld:
	var r := MazeUtil.game_rules()
	r["wave"]["first_build_ticks"] = 10000000
	var w := SimWorld.new(seed_value)
	assert_true(w.setup(r, MazeUtil.shop()))
	return w

func test_game_map_is_small_and_has_rocks() -> void:
	var w := _game_world(1)
	assert_true(w.map.width <= 28 and w.map.width >= 24)
	var total := 0
	for s in 20:
		total += _game_world(s).map.rock_count()
	assert_true(total > 20 * 10, "Felsen vorhanden: %d" % total)

func test_path_always_exists_with_rocks() -> void:
	for s in 150:
		var w := _game_world(s)
		assert_true(w.map.path_exists(), "Seed %d: Weg Spawn -> CPs -> Ziel" % s)
		assert_true(w.map.path_length() > 0)

func test_rocks_not_in_zones_and_not_buildable() -> void:
	for s in 30:
		var m := _game_world(s).map
		for y in m.height:
			for x in m.width:
				var c := Vector2i(x, y)
				if m.is_rock(c):
					assert_true(not m.is_zone(c), "Seed %d: Fels in Zone %s" % [s, str(c)])
					assert_true(not m.is_buildable(c))
					assert_true(m.is_solid(c), "Fels blockiert Gegner")

func test_rocks_deterministic_and_seed_dependent() -> void:
	var a := _game_world(7).map
	var b := _game_world(7).map
	assert_eq(a.fingerprint(), b.fingerprint())
	var seen := {}
	for s in 12:
		seen[_game_world(s).map.fingerprint()] = true
	assert_true(seen.size() >= 10, "verschiedene Seeds, verschiedene Karten")
	for y in a.height:
		for x in a.width:
			assert_eq(a.is_rock(Vector2i(x, y)), b.is_rock(Vector2i(x, y)))

func test_build_on_rock_rejected_with_reason() -> void:
	var w := _game_world(3)
	var rock := Vector2i(-1, -1)
	for y in w.map.height:
		for x in w.map.width:
			if rock.x < 0 and w.map.is_rock(Vector2i(x, y)):
				rock = Vector2i(x, y)
	assert_true(rock.x >= 0)
	assert_eq(w.try_build(0, "stone", rock), "rock")
	assert_eq(w.preview_build(0, "stone", rock, true), "rock")
	assert_eq(BuildPreview.reason_text("rock") != "", true)

func test_enemies_walk_around_rocks() -> void:
	for s in 6:
		var w := _game_world(s)
		var e := w.spawn_enemy(0, 100000)
		var guard := 0
		while e.alive and guard < 20 * 600:
			assert_true(not w.map.is_rock(e.cur), "Seed %d: Gegner auf Fels" % s)
			w.step()
			guard += 1
		assert_true(not e.alive, "Gegner erreicht das Ziel")

func test_snapshot_restores_rocks_and_rejects_tower_on_rock() -> void:
	var w := _game_world(5)
	var w2 := SimWorld.from_dict(w.to_dict(), w.rules, w.shop_defs)
	assert_true(w2 != null)
	assert_eq(w2.map.fingerprint(), w.map.fingerprint())
	assert_eq(w2.state_hash(), w.state_hash())
	var rock := Vector2i(-1, -1)
	for y in w.map.height:
		for x in w.map.width:
			if rock.x < 0 and w.map.is_rock(Vector2i(x, y)):
				rock = Vector2i(x, y)
	var d := w.to_dict()
	var t := Tower.new(w.shop_defs["stone"], rock, 0)
	t.id = d["next_id"]
	d["next_id"] += 1
	d["entities"].append(t.to_dict())
	assert_eq(SimWorld.from_dict(d, w.rules, w.shop_defs), null, "Turm auf Fels abgelehnt")

func test_rock_data_validated() -> void:
	var r := MazeUtil.game_rules()
	r["map"]["rocks"]["walls"] = 999
	assert_ne(SimWorld.data_error(r, MazeUtil.shop()), "")
	r = MazeUtil.game_rules()
	r["map"]["rocks"].erase("gap")
	assert_ne(SimWorld.data_error(r, MazeUtil.shop()), "")

func test_bot_plays_game_map() -> void:
	var res := TdBot.play(MazeUtil.game_rules(), MazeUtil.shop(), 11, "maze", 20 * 60 * 3)
	assert_true(res["wave"] >= 1)
	assert_true(res["towers"] > 0)
