extends "res://tests/test_case.gd"
## Karte (MapDef/MapGen): festes 40x40-Feld, Spawn/Ziel/Checkpoints, Zonen, Seed-Determinismus.

func test_map_size_and_fixed_points_from_rules() -> void:
	var w := MazeUtil.world(1)
	var r := MazeUtil.rules()
	assert_eq(w.map.width, 40)
	assert_eq(w.map.height, 40)
	assert_eq(w.map.spawn, Vector2i(r["map"]["spawn"][0], r["map"]["spawn"][1]))
	assert_eq(w.map.goal, Vector2i(r["map"]["goal"][0], r["map"]["goal"][1]))
	assert_eq(w.map.checkpoints.size(), 3)
	assert_eq(w.map.leg_count(), 4)

func test_spawn_top_left_goal_bottom_right() -> void:
	var m := MazeUtil.world(1).map
	assert_true(m.spawn.x < 10 and m.spawn.y < 10)
	assert_true(m.goal.x > 30 and m.goal.y > 30)

func test_checkpoints_inside_regions_and_seed_deterministic() -> void:
	var regions: Array = MazeUtil.rules()["map"]["checkpoint_regions"]
	var seen := {}
	for s in 12:
		var m := MazeUtil.world(s).map
		for i in 3:
			var c: Vector2i = m.checkpoints[i]
			var r: Array = regions[i]
			assert_true(c.x >= r[0] and c.x <= r[2] and c.y >= r[1] and c.y <= r[3], "Seed %d CP%d %s" % [s, i, str(c)])
		seen[str(m.checkpoints)] = true
		assert_eq(MazeUtil.world(s).map.checkpoints, m.checkpoints, "gleicher Seed => gleiche Checkpoints")
	assert_true(seen.size() > 3, "verschiedene Seeds geben verschiedene Checkpoints")

func test_zones_around_points_are_not_buildable() -> void:
	var m := MazeUtil.world(2).map
	var pts: Array[Vector2i] = [m.spawn, m.goal]
	pts.append_array(m.checkpoints)
	for p in pts:
		assert_true(m.is_zone(p))
		assert_true(not m.is_buildable(p))
		assert_true(not m.is_buildable(p + Vector2i(2, 2)) or not m.in_bounds(p + Vector2i(2, 2)))
	assert_true(m.is_buildable(Vector2i(20, 20)) or m.is_zone(Vector2i(20, 20)))
	assert_true(not m.is_buildable(Vector2i(-1, 5)))
	assert_true(not m.is_buildable(Vector2i(40, 5)))

func test_initial_path_exists_through_all_checkpoints() -> void:
	for s in 20:
		var m := MazeUtil.world(s).map
		assert_true(m.path_exists(), "Seed %d" % s)
		var cells := m.path_cells()
		assert_eq(cells.size() - 1, m.path_length())
		assert_eq(cells[0], m.spawn)
		assert_eq(cells[-1], m.goal)
		# Checkpoints in Reihenfolge besucht
		var idx := -1
		for cp in m.checkpoints:
			var j := cells.find(cp)
			assert_true(j > idx, "Seed %d: Checkpoint %s in falscher Reihenfolge" % [s, str(cp)])
			idx = j

func test_fingerprint_changes_with_seed_not_with_towers() -> void:
	var a := MazeUtil.world(1)
	var fp := a.map.fingerprint()
	assert_true(MazeUtil.build(a, Vector2i(20, 20)) or true)
	assert_eq(a.map.fingerprint(), fp)
	assert_ne(MazeUtil.world(2).map.fingerprint(), fp)
