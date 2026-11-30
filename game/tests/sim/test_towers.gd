extends "res://tests/test_case.gd"

func _world(seed_value := 1) -> SimWorld:
	var w := SimWorld.new(seed_value)
	w.setup(Registry.load_json("res://data/maps/map_01.json"),
		Registry.load_dir("res://data/enemies"),
		Registry.load_json("res://data/waves/waves_01.json"),
		Registry.load_dir("res://data/towers"))
	return w

func _place(w: SimWorld, cell: Vector2i, seq := 0) -> void:
	w.submit(PlaceTowerCommand.make(0, w.tick, seq, "arrow", cell))

func test_place_tower_costs_gold() -> void:
	var w := _world()
	_place(w, Vector2i(2, 4))
	w.step()
	assert_eq(w.gold, 50)
	assert_true(w.tower_at(Vector2i(2, 4)) != null)

func test_invalid_placements_rejected() -> void:
	var w := _world()
	_place(w, Vector2i(2, 3), 0)  # Pfad
	_place(w, Vector2i(2, 4), 1)
	_place(w, Vector2i(2, 4), 2)  # belegt
	w.step()
	assert_eq(w.gold, 50)
	w.gold = 10
	_place(w, Vector2i(5, 5))     # zu teuer
	w.step()
	assert_eq(w.gold, 10)

func test_tower_kills_enemy_and_pays_bounty() -> void:
	var w := _world()
	_place(w, Vector2i(2, 4))
	w.step()
	var e := w.spawn_enemy("grunt")
	var g := w.gold
	var n := 0
	while e.alive and n < 300:
		w.step()
		n += 1
	assert_true(not e.alive)
	assert_eq(w.base_hp, 20)
	assert_eq(w.gold, g + 5)

func test_towers_can_win_level() -> void:
	var w := _world()
	w.gold = 2000
	var cells := [Vector2i(2,4), Vector2i(3,4), Vector2i(2,2), Vector2i(3,2), Vector2i(5,2), Vector2i(6,2), Vector2i(7,3), Vector2i(9,3)]
	for i in cells.size():
		_place(w, cells[i], i)
	w.run(2500)
	assert_true(w.is_won(), "hp=%d enemies=%d" % [w.base_hp, w.enemy_count()])

func test_command_survives_serialization() -> void:
	var w := _world()
	var c := Command.from_dict(PlaceTowerCommand.make(1, 0, 0, "arrow", Vector2i(2, 4)).to_dict())
	w.submit(c)
	w.step()
	assert_true(w.tower_at(Vector2i(2, 4)) != null)
