extends "res://tests/test_case.gd"
## Pause-Bauen (ADR-0021): im Solo-Pausemodus (Tempo 0) wirken Bauen/Verkaufen/Behalten/Kombinieren sofort, ohne
## Spielzeit und ohne dass das Sim-Budget (MAX_FIELD_OPS_PER_TICK) schnelle Klicks ablehnt.

func _free_cells(w: SimWorld, n: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in w.map.height:
		for x in w.map.width:
			var c := Vector2i(x, y)
			var far := true
			for o in out:
				if absi(o.x - c.x) + absi(o.y - c.y) < 4:
					far = false
			if far and w.preview_build(0, "stone", c, true) == "":
				out.append(c)
				if out.size() >= n:
					return out
	return out

func _runner() -> LevelRunner:
	var r := LevelRunner.new()
	r.start(11, {"start_gold": 5000})
	return r

func _rejections(r: LevelRunner) -> Array:
	return r.events.filter(func(e): return str(e["type"]).ends_with("_rejected"))

func test_budget_batch_is_the_cause_without_freeze() -> void:
	# Reproduktion der Ursache: viele Commands im selben Tick (Pause staut sie) -> Budget lehnt ab.
	var w := MazeUtil.world(1)
	for i in 6:
		w.submit(BuildCommand.make(0, 2, i, "stone", Vector2i(20 + 3 * i, 20)))
	w.tick = 2
	w.step()
	var budget := w.events.filter(func(e): return e.get("reason", "") == "budget")
	assert_eq(budget.size(), 6 - SimWorld.MAX_FIELD_OPS_PER_TICK)

func test_paused_builds_apply_immediately_without_time() -> void:
	var r := _runner()
	var w := r.sim as SimWorld
	var cells := _free_cells(w, 8)
	assert_eq(cells.size(), 8)
	r.speed = 0
	var tick0 := w.tick
	var left0 := w.build_ticks_left()
	for c in cells:
		MaulActions.build(r, "stone", c)
		assert_true(w.building_at(c) != null, "sofort sichtbar: %s" % c)
	assert_eq(_rejections(r), [], "kein budget-Reject")
	assert_eq(w.tick, tick0, "keine Spielzeit")
	assert_eq(w.build_ticks_left(), left0, "Bauphasen-Timer unveraendert")
	# Weiter laufen: nichts doppelt, keine Reste
	r.speed = 1
	for i in 5:
		r._process(LevelRunner.TICK_DT)
	assert_eq(w.buildings.size(), 8)
	r.free()

func test_frozen_equals_normal_tick_hash() -> void:
	var a := _runner()
	var b := _runner()
	var wa := a.sim as SimWorld
	var wb := b.sim as SimWorld
	var cells := _free_cells(wa, 2)
	a.speed = 0
	MaulActions.build(a, "stone", cells[0])
	MaulActions.build(a, "stone", cells[1])
	# b: dieselben Commands zum aktuellen Tick, dann genau ein Tick
	wb.submit(BuildCommand.make(0, wb.tick, 0, "stone", cells[0]))
	wb.submit(BuildCommand.make(0, wb.tick, 1, "stone", cells[1]))
	wb.apply_commands_frozen()   # entspricht dem Befehlsteil eines Ticks
	assert_eq(wa.state_hash() != 0, true)
	# Snapshot-Roundtrip der gefrorenen Welt
	var snap := SimWorld.from_dict(wa.to_dict(), wa.rules, a.mode.load_shop())
	assert_true(snap != null)
	assert_eq(snap.state_hash(), wa.state_hash())
	# Beide gleich vor dem Weiterlaufen und nach einem Tick
	assert_eq(wa.state_hash(), wb.state_hash())
	wa.step()
	wb.step()
	assert_eq(wa.state_hash(), wb.state_hash())
	a.free()
	b.free()

func test_paused_sell_keep_combine_and_enemies_do_not_move() -> void:
	var w := MazeUtil.world(3)
	var r := LevelRunner.new()
	# Welt direkt in den Runner haengen (Solo-Quelle)
	r.mode = ModeRegistry.default_mode()
	r.mode.register_commands()
	r.sim = w
	r.tick_source = SoloTickSource.new()
	r.tick_source.world = w
	r.speed = 0
	assert_true(r.is_frozen_solo())
	var e := w.spawn_enemy(0, 100000)
	var cur := e.cur
	var xy := [e.x, e.y]
	var cells := _free_cells(w, 4)
	# Hand platzieren, dann behalten
	var hand: Array = w.hands[0].duplicate()
	for i in 3:
		MaulActions.build(r, hand[i], cells[i])
	assert_eq(w.buildings.size(), 3)
	MaulActions.keep(r, cells[0])
	assert_eq(w.drawn[0].size(), 0)
	assert_eq(w.hands[0].size(), 0, "Rest wird zu Steinen")
	var stones := 0
	for b in w.buildings:
		if b.def_id == "stone":
			stones += 1
	assert_eq(stones, 2)
	MaulActions.sell(r, cells[1])
	assert_true(w.building_at(cells[1]) == null, "verkauft ist sofort weg")
	assert_eq(w.buildings.size(), 2, "Eintrag bereits entfernt")
	assert_eq(_rejections(r), [])
	assert_eq(e.cur, cur)
	assert_eq([e.x, e.y], xy)
	assert_eq(w.tick, 0)
	r.free()

func test_combine_paused() -> void:
	var w := MazeUtil.world(3)
	var r := LevelRunner.new()
	r.mode = ModeRegistry.default_mode()
	r.mode.register_commands()
	r.sim = w
	r.tick_source = SoloTickSource.new()
	r.tick_source.world = w
	w.try_build(0, "single", Vector2i(20, 20))
	w.try_build(0, "single", Vector2i(22, 20))
	r.speed = 0
	MaulActions.combine(r, Vector2i(20, 20), Vector2i(22, 20))
	assert_eq(w.building_at(Vector2i(20, 20)).def_id, "single_2")
	assert_true(w.building_at(Vector2i(22, 20)) == null)
	assert_eq(w.tick, 0)
	r.free()

func test_spreading_solo_fast_clicks_never_hit_budget() -> void:
	var r := _runner()
	var w := r.sim as SimWorld
	var cells := _free_cells(w, 8)
	r.speed = 1
	for c in cells:   # 8 Klicks im selben Frame (extrem schneller als ~8/s)
		MaulActions.build(r, "stone", c)
	for i in 30:
		r._process(LevelRunner.TICK_DT)
	assert_eq(_rejections(r), [], "keine Ablehnung")
	assert_eq(w.buildings.size(), 8)
	r.free()

func test_spreading_keeps_order() -> void:
	var src := SoloTickSource.new()
	var w := MazeUtil.world(1)
	src.world = w
	for i in 5:
		src.submit_local(BuildCommand.make(0, 0, 0, "stone", Vector2i(10 + i, 10)))
	src.submit_local(ReadyCommand.make(0, 0, 0, true))
	var ticks: Array = []
	for t in w._pending.keys():
		for c in w._pending[t]:
			ticks.append([c.seq, t])
	ticks.sort()
	for i in range(1, ticks.size()):
		assert_true(ticks[i][1] >= ticks[i - 1][1], "Tick wachsend mit seq")
	for t in w._pending.keys():
		var heavy := 0
		for c in w._pending[t]:
			heavy += c.field_cost()
		assert_true(heavy <= Command.MAX_HEAVY_PER_TICK)

func test_hud_pause_suffix() -> void:
	assert_eq(HudModel.pause_suffix(false, true), "")
	assert_true(HudModel.pause_suffix(true, true) != "")
	assert_true(HudModel.pause_suffix(true, true) != HudModel.pause_suffix(true, false), "Hinweis nur in der Bauphase")
	TranslationServer.set_locale("de")
	assert_true(HudModel.pause_suffix(true, true).contains("Bauen möglich"))
