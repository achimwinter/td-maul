extends "res://tests/test_case.gd"
## Flowfield/BFS (ADR-0016): Distanzen, Hindernisse, unerreichbare Kacheln, feste Tie-Breaks.

func _solid(w: int, h: int, cells: Array) -> PackedByteArray:
	var s := PackedByteArray()
	s.resize(w * h)
	s.fill(0)
	for c in cells:
		s[c.y * w + c.x] = 1
	return s

func test_open_field_manhattan_distances() -> void:
	var f := Pathing.flowfield(8, 6, _solid(8, 6, []), Vector2i(2, 3))
	assert_eq(f[3 * 8 + 2], 0)
	assert_eq(f[0 * 8 + 0], 5)
	assert_eq(f[5 * 8 + 7], 7)

func test_wall_forces_detour_and_closed_wall_is_unreachable() -> void:
	var wall := []
	for y in range(0, 5):
		wall.append(Vector2i(3, y))
	var f := Pathing.flowfield(8, 6, _solid(8, 6, wall), Vector2i(6, 0))
	assert_eq(f[0 * 8 + 1], 15, "um die Mauer herum (ueber y=5)")
	wall.append(Vector2i(3, 5))
	f = Pathing.flowfield(8, 6, _solid(8, 6, wall), Vector2i(6, 0))
	assert_eq(f[0 * 8 + 1], -1)
	assert_eq(f[0 * 8 + 6], 0)

func test_blocked_or_outside_target_gives_unreachable_everywhere() -> void:
	var f := Pathing.flowfield(4, 4, _solid(4, 4, [Vector2i(1, 1)]), Vector2i(1, 1))
	for v in f:
		assert_eq(v, -1)
	f = Pathing.flowfield(4, 4, _solid(4, 4, []), Vector2i(9, 9))
	assert_eq(f[0], -1)

func test_next_step_tie_break_is_fixed() -> void:
	# von (0,0) nach (2,2): rechts und unten sind gleich gut -> DIRS-Reihenfolge: zuerst rechts
	var f := Pathing.flowfield(5, 5, _solid(5, 5, []), Vector2i(2, 2))
	assert_eq(Pathing.next_step(f, 5, 5, Vector2i(0, 0)), Vector2i(1, 0))
	# von (4,4) nach (2,2): links (3,4) und oben (4,3) gleich gut -> links vor oben
	assert_eq(Pathing.next_step(f, 5, 5, Vector2i(4, 4)), Vector2i(3, 4))
	assert_eq(Pathing.next_step(f, 5, 5, Vector2i(2, 2)), Vector2i(2, 2), "am Ziel bleibt er stehen")

func test_next_step_walks_to_target_with_strictly_decreasing_distance() -> void:
	var wall := [Vector2i(2, 0), Vector2i(2, 1), Vector2i(2, 2), Vector2i(2, 3), Vector2i(4, 4), Vector2i(4, 3), Vector2i(4, 2)]
	var f := Pathing.flowfield(7, 6, _solid(7, 6, wall), Vector2i(6, 0))
	var cur := Vector2i(0, 0)
	var steps := 0
	while cur != Vector2i(6, 0) and steps < 100:
		var n := Pathing.next_step(f, 7, 6, cur)
		assert_true(f[n.y * 7 + n.x] == f[cur.y * 7 + cur.x] - 1)
		cur = n
		steps += 1
	assert_eq(steps, f[0])

func test_four_neighbourhood_only() -> void:
	# Diagonale Luecke: (1,0) und (0,1) blockiert -> (0,0) ist von (1,1) aus nicht erreichbar
	var f := Pathing.flowfield(3, 3, _solid(3, 3, [Vector2i(1, 0), Vector2i(0, 1)]), Vector2i(2, 2))
	assert_eq(f[0], -1)

func test_flowfield_is_deterministic() -> void:
	var w := MazeUtil.world(5)
	var a := w.map.path_cells()
	var b := MazeUtil.world(5).map.path_cells()
	assert_eq(a, b)
