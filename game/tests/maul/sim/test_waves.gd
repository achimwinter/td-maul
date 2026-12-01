extends "res://tests/test_case.gd"
## Wellen, Gegnertypen, Bau-/Wellenphase, Leben, Sieg/Niederlage.

func _cfg() -> Dictionary:
	return MazeUtil.rules()["wave"]

func _types() -> Array:
	return MazeUtil.rules()["enemy_types"]

func test_speed_is_one_tile_per_second() -> void:
	var w := MazeUtil.world()
	var e := w.spawn_enemy(0, 10)   # normal: 1000
	var start := e.cur
	w.run(SimWorld.TICKS_PER_SECOND)
	assert_ne(e.cur, start)
	assert_eq(e.sub, 0, "genau eine Kachel pro Sekunde")
	assert_eq(w.map.field_at(0, e.cur), w.map.field_at(0, start) - 1)

func test_speed_is_exact_for_odd_speeds() -> void:
	var r := MazeUtil.rules()
	r["wave"]["first_build_ticks"] = 10000000
	r["enemy_types"][0]["speed"] = 1010
	var w := SimWorld.new(1)
	w.setup(r, MazeUtil.shop())
	var e := w.spawn_enemy(0, 10)
	w.run(SimWorld.TICKS_PER_SECOND)
	assert_eq(w.map.field_at(0, e.cur) , w.map.field_at(0, w.map.spawn) - 1)
	assert_eq(e.sub, 10)

func test_enemy_walks_checkpoints_in_order_and_hurts_at_goal() -> void:
	var w := MazeUtil.world(1)
	var e := w.spawn_enemy(0, 10)
	var visited: Array[Vector2i] = []
	var guard := 0
	while e.alive and guard < 20 * 400:
		w.step()
		guard += 1
		for cp in w.map.checkpoints:
			if e.cur == cp and not visited.has(cp):
				visited.append(cp)
	assert_eq(visited, w.map.checkpoints, "alle Checkpoints in fester Reihenfolge")
	assert_true(not e.alive)
	assert_eq(w.lives, 30 - 1)
	assert_eq(guard / SimWorld.TICKS_PER_SECOND, w.map.path_length(), "Laufzeit = Weglaenge bei 1 Kachel/s")

func test_hp_grows_exponentially() -> void:
	var d := WaveDirector.new(_cfg(), _types())
	assert_eq(d.hp_for_wave(0), 10)
	assert_eq(d.hp_for_wave(1), 11)
	assert_true(d.hp_for_wave(30) > d.hp_for_wave(10) * 3)
	assert_true(d.hp_for_wave(11) > d.hp_for_wave(10))

func test_hp_saturates_instead_of_overflowing() -> void:
	var d := WaveDirector.new(_cfg(), _types())
	var prev := 0
	for n in 600:
		var hp := d.hp_for_wave(n)
		assert_true(hp > 0 and hp >= prev, "Welle %d: hp %d" % [n, hp])
		prev = hp
	assert_eq(d.hp_for_wave(599), WaveDirector.MAX_HP)

func test_type_schedule_cycle_air_every_5th_and_boss_every_10th() -> void:
	var d := WaveDirector.new(_cfg(), _types())
	var names: Array[String] = []
	for n in 12:
		names.append(_types()[d.type_for_wave(n)]["id"])
	assert_eq(names, ["normal", "fast", "heavy", "armored", "air", "normal", "armored", "normal", "fast", "boss", "armored", "swarm"])
	assert_true(d.is_boss_wave(9) and d.is_boss_wave(19) and not d.is_boss_wave(10))

func test_build_phase_then_wave_then_build_phase() -> void:
	var w := MazeUtil.default_world(1)
	var first: int = _cfg()["first_build_ticks"]
	assert_true(w.director.in_build_phase())
	assert_eq(w.build_ticks_left(), first)
	w.run(first - 1)
	assert_eq(w.wave_number(), 0)
	assert_eq(w.enemy_count(), 0)
	w.step()
	assert_eq(w.wave_number(), 1)
	assert_true(not w.director.in_build_phase())
	assert_eq(w.build_ticks_left(), 0)
	assert_true(w.enemy_count() >= 1, "erster Gegner sofort")
	assert_eq(w.events.filter(func(e): return e["type"] == "wave_started")[0]["enemy_type"], "normal")

func test_wave_spawn_counts_and_hp_by_type() -> void:
	# Welle fuer Welle direkt starten und Spawn-Queue pruefen
	var w := MazeUtil.world(1)
	var d := w.director
	for n in 10:
		d.phase = WaveDirector.PHASE_BUILD
		d.timer = 1
		d._queue.clear()
		d._next = 0
		w.lives = 1000
		for e in w.enemies:
			e.alive = false
		w.enemies.clear()
		d.step(w)
		var ti := d.type_for_wave(n)
		var t: Dictionary = _types()[ti]
		assert_eq(d._queue.size(), int(t["count"]), "Welle %d Anzahl" % n)
		var want := maxi(1, Fx.mulpermille(d.hp_for_wave(n), t["hp_permille"]))
		for q in d._queue:
			assert_eq(q[1], ti)
			assert_eq(q[2], want)
	assert_eq(_types()[d.type_for_wave(9)]["id"], "boss")

func test_wave_ends_when_field_is_clear_then_build_timer() -> void:
	var r := MazeUtil.rules()
	r["wave"]["first_build_ticks"] = 5
	r["start_gold"] = 1000000
	r["enemy_types"][0]["count"] = 2
	var w := SimWorld.new(1)
	w.setup(r, MazeUtil.shop())
	w.run(5)
	assert_eq(w.wave_number(), 1)
	var cleared := false
	for i in 20 * 300:
		w.step()
		if w.events.any(func(e): return e["type"] == "wave_cleared"):
			cleared = true
			break
	assert_true(cleared)
	assert_true(w.director.in_build_phase())
	assert_eq(w.build_ticks_left(), r["wave"]["build_ticks"])
	assert_eq(w.lives, 30 - 2)

func test_kill_reward_goes_to_tower_owner_by_type() -> void:
	var w := MazeUtil.world()
	var e := w.spawn_enemy(2, 999)   # armored: gold 6
	var g1 := w.gold_of(1)
	var g0 := w.gold_of(0)
	e.take_damage(w, 999999, 1)
	assert_eq(w.gold_of(1), g1 + 6)
	assert_eq(w.gold_of(0), g0)
	assert_eq(w.kills, 1)

func test_armor_reduces_damage_but_not_below_one() -> void:
	var w := MazeUtil.world()
	var e := w.spawn_enemy(2, 1000)   # armored (Ruestung aus den Daten)
	var dealt := 10 * (1000 - e.armor_permille) / 1000
	e.take_damage(w, 10, 0)
	assert_eq(e.hp, 1000 - dealt)
	e.take_damage(w, 1, 0)
	assert_eq(e.hp, 1000 - dealt - 1, "mindestens 1 Schaden")

func test_boss_costs_more_lives() -> void:
	var w := MazeUtil.world()
	var b := w.spawn_enemy(4, 10)
	var steps := 0
	while b.alive and steps < 20 * 600 * 2:
		w.step()
		steps += 1
	assert_eq(w.lives, 30 - 5)

func test_game_over_when_lives_gone() -> void:
	var w := MazeUtil.default_world(1)
	w.run(20 * 60 * 20)   # 20 Minuten ohne Verteidigung
	assert_true(w.is_lost())
	assert_true(w.is_over() and not w.is_won())
	var t := w.tick
	w.step()
	assert_eq(w.tick, t, "nach der Niederlage steht die Sim")

func test_win_after_win_wave_with_strong_defense() -> void:
	var r := MazeUtil.rules()
	r["wave"]["first_build_ticks"] = 2
	r["wave"]["build_ticks"] = 2
	r["wave"]["win_wave"] = 3
	r["wave"]["spawn_gap_ticks"] = 2
	for t in r["enemy_types"]:
		t["count"] = 2
		t["speed"] = 20000
	var w := SimWorld.new(1)
	w.setup(r, MazeUtil.shop())
	w.run(20 * 200)
	assert_true(w.is_won(), "wave %d lives %d" % [w.wave_number(), w.lives])
	assert_eq(w.wave_number(), 3)
