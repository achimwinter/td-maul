extends "res://tests/test_case.gd"

func _rules() -> Dictionary:
	var r: Dictionary = Registry.load_json("res://data/rogue/rules.json")
	r["map"]["width"] = 40
	r["map"]["height"] = 40
	r["map"]["margin"] = 6
	return r

func _world(seed_value := 1) -> RogueSimWorld:
	var w := RogueSimWorld.new(seed_value)
	w.setup(_rules())
	return w

func test_speed_is_one_tile_per_second() -> void:
	var w := _world()
	var e := w.spawn_enemy(0, 10)
	w.run(RogueSimWorld.TICKS_PER_SECOND)       # 1 s
	assert_eq(e.idx, 1)
	w.run(RogueSimWorld.TICKS_PER_SECOND * 4)   # +4 s
	assert_eq(e.idx, 5)

func test_enemy_reaches_base_and_hurts() -> void:
	var r := _rules()
	r["wave"]["first_tick"] = 100000   # keine Welle stört den einzelnen Gegner
	var w := RogueSimWorld.new(1)
	w.setup(r)
	var e := w.spawn_enemy(0, 10)
	var secs: int = e.road.size() - 1
	w.run(secs * RogueSimWorld.TICKS_PER_SECOND)
	assert_true(not e.alive)
	assert_eq(w.base_hp, w.rules["base_hp"] - 1)

func test_hp_grows_exponentially() -> void:
	var d := RogueWaveDirector.new(_rules()["wave"])
	assert_eq(d.hp_for_wave(0), 10)
	assert_eq(d.hp_for_wave(1), 11)
	assert_true(d.hp_for_wave(30) > d.hp_for_wave(10) * 3)
	assert_true(d.hp_for_wave(11) > d.hp_for_wave(10))

func test_wave_spawns_per_road_at_edge() -> void:
	var w := _world()
	w.run(int(w.rules["wave"]["first_tick"]) + 1)  # erste Welle
	assert_eq(w.wave_number(), 1)
	assert_true(w.enemy_count() >= 4)  # je Straße mindestens der erste Gegner
	for e in w.entities:
		if e is RogueEnemy:
			assert_true(e.idx <= 1)

func test_kill_rewards_constant() -> void:
	var w := _world()
	var g := w.gold
	var e := w.spawn_enemy(0, 999)
	e.take_damage(w, 999)
	assert_eq(w.gold, g + int(w.rules["enemy"]["gold"]))
	assert_eq(w.exp, int(w.rules["enemy"]["exp"]))
	assert_eq(w.kills, 1)

func test_game_over_when_base_falls() -> void:
	var w := _world()
	w.run(20 * 60 * 10)  # 10 Minuten ohne Verteidigung
	assert_true(w.is_lost())

func test_same_seed_same_hash() -> void:
	var a := _world(9)
	var b := _world(9)
	a.run(1500); b.run(1500)
	assert_eq(a.state_hash(), b.state_hash())

func test_hp_saturates_instead_of_overflowing() -> void:
	## Regression #50: ab Welle ~245 lief hp*1150 ueber int64 und wurde negativ.
	var d := RogueWaveDirector.new(Registry.load_json("res://data/rogue/rules.json")["wave"])
	var prev := 0
	for n in 400:
		var hp := d.hp_for_wave(n)
		assert_true(hp > 0, "Welle %d: hp %d" % [n, hp])
		assert_true(hp >= prev, "HP darf nie fallen (Welle %d)" % n)
		prev = hp
	assert_eq(d.hp_for_wave(399), RogueWaveDirector.MAX_HP)

func test_enemy_speed_is_exact() -> void:
	var w := _world()
	var e := RogueEnemy.new(w.map.roads[0], 10, 1010, 1)   # 1,010 Kacheln/s
	for i in RogueSimWorld.TICKS_PER_SECOND:
		e.step(w)
	assert_eq(e.idx * Fx.ONE + e.sub, 1010)
