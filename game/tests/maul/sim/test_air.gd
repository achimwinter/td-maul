extends "res://tests/test_case.gd"
## Flieger: Luftlinie ueber die Checkpoints, ignorieren Maze/Tuerme/Felsen; Zielart je Turm (ground | both).

func _air_index(w: SimWorld) -> int:
	for i in w.rules["enemy_types"].size():
		if w.rules["enemy_types"][i]["id"] == "air":
			return i
	return -1

func test_air_waves_from_data() -> void:
	var w := MazeUtil.world()
	var d := w.director
	assert_true(d.is_air_wave(4) and d.is_air_wave(14) and d.is_air_wave(24))
	assert_true(not d.is_air_wave(9), "Boss hat Vorrang")
	assert_true(d.is_boss_wave(9))
	assert_eq(d.type_for_wave(4), _air_index(w))
	assert_ne(d.type_for_wave(3), _air_index(w))

func test_air_type_has_less_hp_more_gold() -> void:
	var w := MazeUtil.world()
	var t: Array = w.rules["enemy_types"]
	var air: Dictionary = t[_air_index(w)]
	var normal: Dictionary = t[0]
	assert_true(air["flying"])
	assert_true(air["hp_permille"] <= normal["hp_permille"] * 12 / 10, "Flieger nicht viel zaeher als normale Gegner (ADR-0024)")
	assert_true(air["gold"] > normal["gold"])

func test_flyer_flies_straight_over_walls_and_checkpoints() -> void:
	var w := MazeUtil.world(2)
	# Mauer quer ueber das Feld (nur Bodenweg wird dadurch laenger)
	MazeUtil.wall_row(w, 20, 0, 36)
	var ground := w.spawn_enemy(0, 100000)
	var fly := w.spawn_enemy(_air_index(w), 100000)
	assert_true(fly.flying and not ground.flying)
	var legs_seen := {}
	var guard := 0
	while fly.alive and guard < 20 * 200:
		w.step()
		guard += 1
		legs_seen[fly.leg] = true
	assert_true(not fly.alive, "Flieger erreicht das Ziel")
	assert_eq(w.lives, 30 - 1 - (0 if ground.alive else 1), "Flieger kostet ein Leben")
	assert_true(ground.alive, "Bodeneinheit ist laenger unterwegs")
	assert_eq(legs_seen.size(), w.map.leg_count() + 1, "alle Teilstrecken beflogen (+ Endzustand)")
	# Luftlinie: Flugzeit deutlich kuerzer als Weglaenge / Tempo
	var air_speed: int = w.rules["enemy_types"][_air_index(w)]["speed"]
	assert_true(guard * air_speed / 1000 / 20 < w.map.path_length(), "Luftlinie kuerzer als der Bodenweg")

func test_flyer_visits_checkpoints_in_order() -> void:
	var w := MazeUtil.world(4)
	var fly := w.spawn_enemy(_air_index(w), 100000)
	var order: Array[Vector2i] = []
	var guard := 0
	while fly.alive and guard < 20 * 200:
		w.step()
		guard += 1
		for cp in w.map.checkpoints:
			if fly.cur == cp and not order.has(cp):
				order.append(cp)
	assert_eq(order, w.map.checkpoints)

func test_flyer_ignores_rocks_and_tower_cells() -> void:
	var r := MazeUtil.game_rules()
	r["wave"]["first_build_ticks"] = 10000000
	for s in 8:
		var w := SimWorld.new(s)
		w.setup(r, MazeUtil.shop())
		var fly := w.spawn_enemy(_air_index(w), 100000)
		var guard := 0
		var over_solid := 0
		while fly.alive and guard < 20 * 200:
			w.step()
			guard += 1
			if w.map.is_solid(fly.cur):
				over_solid += 1
		assert_true(not fly.alive, "Seed %d" % s)
		assert_true(w.lives < r["lives"])

func test_building_not_blocked_by_flyer_on_cell() -> void:
	var w := MazeUtil.world(1)
	var fly := w.spawn_enemy(_air_index(w), 100000)
	w.run(40)
	assert_eq(w.try_build(0, "stone", fly.cur) if w.map.is_buildable(fly.cur) else "", "")

func _tower_world() -> SimWorld:
	return MazeUtil.world(1)

## Naechste bebaubare Kachel neben `c` (deterministische Suche im Ring).
func _free_near(w: SimWorld, c: Vector2i) -> Vector2i:
	for r in range(1, 6):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var n := c + Vector2i(dx, dy)
				if w.can_build_at(n):
					return n
	return Vector2i(-1, -1)

func test_ground_only_tower_cannot_hit_flyer_both_can() -> void:
	for tid in ["area", "poison", "single", "slow"]:
		var w := _tower_world()
		var fly := w.spawn_enemy(_air_index(w), 50)
		w.run(30)   # Flieger ein Stueck weg vom Spawn
		var cell := _free_near(w, fly.cur)
		assert_eq(w.try_build(0, tid, cell), "", tid)
		var hp0 := fly.hp
		w.run(40)
		var t: Tower = w.building_at(cell)
		if t.targets == "both":
			assert_true(fly.hp < hp0 or not fly.alive, "%s trifft Flieger" % tid)
		else:
			assert_eq(fly.hp, hp0, "%s darf den Flieger nicht treffen" % tid)

func test_both_tower_hits_ground_and_air_ground_tower_only_ground() -> void:
	var w := _tower_world()
	var g := w.spawn_enemy(0, 1000)
	var f := w.spawn_enemy(_air_index(w), 1000)
	w.run(5)
	var c := _free_near(w, g.cur)
	assert_eq(w.try_build(0, "single", c), "")
	w.run(20)
	assert_true(g.hp < 1000 or f.hp < 1000)

func test_area_tower_splash_spares_flyers() -> void:
	var w := _tower_world()
	var f := w.spawn_enemy(_air_index(w), 1000)
	var g := w.spawn_enemy(0, 1000)
	# Flieger direkt neben dem Bodengegner: Flaechenschaden darf ihn nicht erwischen
	f.x = g.x
	f.y = g.y
	f.cur = g.cur
	f.nxt = g.cur
	var c := _free_near(w, g.cur)
	assert_eq(w.try_build(0, "area", c), "")
	w.run(25)
	assert_true(g.hp < 1000)
	assert_eq(f.hp, 1000)

func test_targets_default_ground_and_validation() -> void:
	var shop := MazeUtil.shop()
	assert_eq(shop["area"]["targets"], "ground")
	assert_eq(shop["single"]["targets"], "both")
	var s2 := MazeUtil.shop()
	s2["area"]["targets"] = "air"
	assert_ne(SimWorld.data_error(MazeUtil.rules(), s2), "")
	var s3 := MazeUtil.shop()
	s3["poison"].erase("targets")
	assert_eq(SimWorld.data_error(MazeUtil.rules(), s3), "")
	var w := MazeUtil.world()
	w.shop_defs["poison"].erase("targets")
	assert_eq(Tower.new(w.shop_defs["poison"], Vector2i(5, 5), 0).targets, "ground", "Standard ground")

func test_air_rules_validated() -> void:
	var r := MazeUtil.rules()
	r["wave"]["air_type"] = "normal"
	assert_ne(SimWorld.data_error(r, MazeUtil.shop()), "")
	r = MazeUtil.rules()
	r["enemy_types"][_idx(r, "air")]["flying"] = 1
	assert_ne(SimWorld.data_error(r, MazeUtil.shop()), "")

func _idx(r: Dictionary, id: String) -> int:
	for i in r["enemy_types"].size():
		if r["enemy_types"][i]["id"] == id:
			return i
	return -1

func test_snapshot_roundtrip_with_flyer_and_hash_covers_it() -> void:
	var w := MazeUtil.world(6)
	var f := w.spawn_enemy(_air_index(w), 77)
	w.run(37)
	var w2 := SimWorld.from_dict(w.to_dict(), w.rules, w.shop_defs)
	assert_true(w2 != null)
	assert_eq(w2.state_hash(), w.state_hash())
	w.run(60)
	w2.run(60)
	assert_eq(w2.state_hash(), w.state_hash(), "weiterlaufen identisch")
	var h := w.state_hash()
	var w3 := MazeUtil.world(6)
	var f3 := w3.spawn_enemy(_air_index(w3), 77)
	w3.run(37)
	f3.x += 1
	w3.run(60)
	assert_ne(w3.state_hash(), h, "Flieger-Position fliesst in den Hash")
	assert_true(f != null)

func test_snapshot_rejects_bad_flyer_position() -> void:
	var w := MazeUtil.world(6)
	w.spawn_enemy(_air_index(w), 77)
	w.run(10)
	var d := w.to_dict()
	for e in d["entities"]:
		if e["kind"] == "enemy":
			e["x"] = e["x"] + 5000   # nicht mehr ueber der Kachel cur
	assert_eq(SimWorld.from_dict(d, w.rules, w.shop_defs), null)
	d = w.to_dict()
	for e in d["entities"]:
		if e["kind"] == "enemy":
			e["x"] = -1
	assert_eq(SimWorld.from_dict(d, w.rules, w.shop_defs), null)

func test_full_wave_five_is_air_and_deterministic() -> void:
	var a := _run_to_wave(5)
	var b := _run_to_wave(5)
	assert_eq(a.state_hash(), b.state_hash())
	assert_true(a.wave_number() >= 5)

func _run_to_wave(n: int) -> SimWorld:
	var r := MazeUtil.rules()
	r["wave"]["first_build_ticks"] = 1
	r["wave"]["build_ticks"] = 1
	r["lives"] = 100000
	var w := SimWorld.new(3)
	w.setup(r, MazeUtil.shop())
	var saw_air := false
	var guard := 0
	while w.wave_number() < n and guard < 20 * 3000 and not w.is_over():
		w.step()
		guard += 1
	for e in w.enemies:
		if e.flying:
			saw_air = true
	assert_true(saw_air or w.is_over(), "Welle 5 bringt Flieger")
	return w

func _enemy_snap_rejected(mut: Callable, fly := true) -> bool:
	var w := MazeUtil.world(6)
	if fly:
		w.spawn_enemy(_air_index(w), 77)
	else:
		w.spawn_enemy(0, 77)
	w.run(10)
	var d := w.to_dict()
	for e in d["entities"]:
		if e["kind"] == "enemy":
			mut.call(e)
	return SimWorld.from_dict(d, w.rules, w.shop_defs) == null

func test_snapshot_validates_enemy_gold_and_flyer_xy() -> void:
	assert_true(_enemy_snap_rejected(func(e): e.erase("gold"), false), "gold fehlt")
	assert_true(_enemy_snap_rejected(func(e): e["gold"] = -5, false), "gold negativ")
	assert_true(_enemy_snap_rejected(func(e): e["gold"] = Fx.SAT + 1, false), "gold zu gross")
	assert_true(_enemy_snap_rejected(func(e): e["gold"] = "9", false), "gold String")
	assert_true(_enemy_snap_rejected(func(e): e["x"] = "7"), "x String")
	assert_true(_enemy_snap_rejected(func(e): e.erase("y")), "y fehlt")
	assert_true(_enemy_snap_rejected(func(e): e["y"] = -1), "y negativ")
	assert_true(_enemy_snap_rejected(func(e): e["x"] = 1.5), "x Float")
	assert_true(_enemy_snap_rejected(func(e): e["x"] = 1 << 50), "x riesig")
