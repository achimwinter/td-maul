extends "res://tests/test_case.gd"

func _world(seed_value := 1) -> SimWorld:
	var w := SimWorld.new(seed_value)
	w.setup(Registry.load_json("res://data/maps/map_01.json"),
		Registry.load_dir("res://data/enemies"),
		Registry.load_json("res://data/waves/waves_01.json"))
	return w

func test_registry_loads_data() -> void:
	var enemies := Registry.load_dir("res://data/enemies")
	assert_eq(enemies["grunt"]["hp"], 100)
	assert_true(enemies.has("runner"))

func test_map_path_and_buildable() -> void:
	var m := MapDef.from_data(Registry.load_json("res://data/maps/map_01.json"))
	assert_true(m.is_path(Vector2i(2, 3)))
	assert_true(m.is_path(Vector2i(4, 2)))
	assert_true(not m.is_buildable(Vector2i(2, 3)))
	assert_true(m.is_buildable(Vector2i(2, 4)))
	assert_true(not m.is_buildable(Vector2i(-1, 0)))

func test_enemy_walks_to_base() -> void:
	var w := _world()
	var e := w.spawn_enemy("grunt")
	var ticks := 0
	while e.alive and ticks < 2000:
		w.step()
		ticks += 1
	assert_true(not e.alive)
	assert_eq(w.base_hp, 19)
	assert_true(ticks > 100 and ticks < 2000, "ticks=%d" % ticks)

func test_waves_spawn_expected_count() -> void:
	var w := _world()
	var spawned := 0
	for i in 1500:
		var before := w.enemy_count()
		w.step()
		# Neu erzeugte Gegner zählen (Gegner verschwinden nur durch Basis)
		spawned += maxi(0, w.enemy_count() - before)
	assert_eq(spawned, 23)

func test_level_runs_to_loss_without_towers() -> void:
	var w := _world()
	w.base_hp = 5
	w.run(3000)
	assert_true(w.is_lost())

func test_same_seed_same_hash() -> void:
	var a := _world(9)
	var b := _world(9)
	a.run(900); b.run(900)
	assert_eq(a.state_hash(), b.state_hash())
