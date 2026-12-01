extends "res://tests/test_case.gd"
## Review-Fixes #4 (Wegsuche-Performance), #6 (Bauen/Verkaufen nur in der Bauphase, setup bricht ab).

## Welt mit Serpentinen-Maze (viele Tuerme), damit der Schnellpfad nicht nur den leeren Fall sieht.
func _maze_world(seed_value := 1) -> SimWorld:
	var w := MazeUtil.world(seed_value)
	for y in [8, 14, 20, 26, 32]:
		var off := 0 if (y / 6) % 2 == 0 else 1
		for x in range(6 + off * 3, 34 + off * 3):
			if x < 40 and x % 7 != 3:
				MazeUtil.build(w, Vector2i(x, y))
	return w

func _fields_of(w: SimWorld, cell: Vector2i) -> Array:
	var out := []
	for f in w.map.fields_if_blocked(cell):
		out.append(f)
	return out

func test_fast_path_equals_full_recompute() -> void:
	var a := _maze_world(2)   # Schnellpfad an
	var b := _maze_world(2)
	b.map.fast_path_enabled = false
	assert_true(a.buildings.size() > 40, "Maze hat Waende")
	assert_eq(a.map.path_length(), b.map.path_length())
	var rng := RngStreams.new(9)
	var n := 0
	for i in 400:
		var c := Vector2i(rng.range_int("t", 40), rng.range_int("t", 40))
		var fa := _fields_of(a, c)
		var fb := _fields_of(b, c)
		assert_eq(fa, fb, "Felder bei %s" % str(c))
		n += 1
		if i % 5 == 0 and not fa.is_empty():   # echt bauen, damit sich das Maze weiterentwickelt
			assert_eq(a.try_build(0, "single", c), b.try_build(0, "single", c))
	assert_true(a.map.fast_hits > 100, "Schnellpfad greift (%d)" % a.map.fast_hits)
	assert_eq(a.map.path_cells(), b.map.path_cells())
	assert_eq(a.state_hash(), b.state_hash(), "Schnellpfad aendert den Zustand nicht")

func test_fast_path_used_for_isolated_tower() -> void:
	var w := MazeUtil.world(1)
	var h0 := w.map.fast_hits
	var s0 := w.map.slow_runs
	assert_eq(w.try_build(0, "single", Vector2i(30, 5)), "")
	assert_true(w.map.fast_hits - h0 >= 3, "Turm abseits des Weges: nur kopieren")
	assert_true(w.map.slow_runs - s0 <= 1)

func test_preview_and_build_share_one_result() -> void:
	var w := MazeUtil.world(1)
	var c := Vector2i(20, 20)
	var runs0 := w.map.fast_hits + w.map.slow_runs
	var p := BuildPreview.evaluate(w, 0, "single", c)
	assert_true(p.ok)
	var after_preview := w.map.fast_hits + w.map.slow_runs - runs0
	assert_eq(after_preview, w.map.leg_count(), "Vorschau = ein Satz Felder (pro Teilstrecke einmal)")
	assert_eq(w.preview_build(0, "single", c), "")
	assert_eq(w.map.path_length_if_blocked(c), p.new_len)
	w.try_build(0, "single", c)
	assert_eq(w.map.fast_hits + w.map.slow_runs - runs0, w.map.leg_count(), "auch der echte Bau rechnet nicht erneut")

func test_preview_is_read_only_and_cache_invalidated_by_changes() -> void:
	var w := _maze_world(1)
	var v := w.map.fields_version
	var c := Vector2i(21, 21)
	var before := w.map.path_cells()
	var f1 := _fields_of(w, c)
	assert_true(not w.map.is_solid(c))
	assert_eq(w.map.fields_version, v)
	assert_eq(w.map.path_cells(), before)
	# Aenderung der Hindernisse verwirft das Probe-Ergebnis
	w.try_build(0, "single", Vector2i(22, 21))
	var f2 := _fields_of(w, c)
	var w2 := _maze_world(1)
	w2.try_build(0, "single", Vector2i(22, 21))
	w2.map.fast_path_enabled = false
	assert_eq(_fields_of(w2, c), f2)

func test_command_budget_per_player_and_tick() -> void:
	var w := MazeUtil.world(1)
	var seq := 0
	for i in 7:
		w.submit(BuildCommand.make(0, 0, seq, "single", Vector2i(20, 20 + i)))
		seq += 1
	w.submit(BuildCommand.make(1, 0, 100, "single", Vector2i(25, 30)))   # anderer Spieler: eigenes Budget
	w.step()
	var ok := 0
	var budget := 0
	for ev in w.events:
		if ev["type"] == "build_rejected" and ev["reason"] == "budget":
			budget += 1
		elif ev["type"] == "tower_built":
			ok += 1
	assert_eq(ok, SimWorld.MAX_FIELD_OPS_PER_TICK + 1, "MAX von Spieler 0 + 1 von Spieler 1")
	assert_eq(budget, 7 - SimWorld.MAX_FIELD_OPS_PER_TICK)
	# naechster Tick: Budget erneuert
	w.submit(BuildCommand.make(0, 1, 0, "single", Vector2i(20, 20)))
	w.step()
	assert_true(w.building_at(Vector2i(20, 20)) != null)

func test_budget_caps_sell_commands_too() -> void:
	var w := MazeUtil.world(1)
	for i in 6:
		w.try_build(0, "single", Vector2i(20, 20 + i))   # direkte Aufrufe: ungedeckelt
	assert_eq(w.buildings.size(), 6)
	for i in 6:
		w.submit(SellCommand.make(0, 0, i, Vector2i(20, 20 + i)))
	w.step()
	assert_eq(w.buildings.size(), 6 - SimWorld.MAX_FIELD_OPS_PER_TICK, "nur MAX_FIELD_OPS_PER_TICK Verkaeufe pro Tick")

func test_cheap_rejections_do_not_consume_budget() -> void:
	var w := MazeUtil.world(1)
	for i in 10:   # alles Zone/ungueltig: keine Wegberechnung
		w.submit(BuildCommand.make(0, 0, i, "single", w.map.spawn))
	w.submit(BuildCommand.make(0, 0, 50, "single", Vector2i(20, 20)))
	w.step()
	assert_true(w.building_at(Vector2i(20, 20)) != null)

func test_build_and_sell_only_in_build_phase() -> void:
	var w := MazeUtil.default_world(1)
	assert_eq(w.try_build(0, "single", Vector2i(20, 20)), "")
	w.golds[0] = 1000
	w.try_ready(0, true)
	for p in w.roster:
		w.try_ready(p, true)
	w.run(2)
	assert_true(not w.director.in_build_phase(), "Welle laeuft")
	assert_eq(w.try_build(0, "single", Vector2i(21, 20)), "phase")
	assert_eq(w.preview_build(0, "single", Vector2i(21, 20)), "phase")
	assert_eq(BuildPreview.evaluate(w, 0, "single", Vector2i(21, 20)).reason, "phase")
	assert_eq(BuildPreview.reason_text("phase"), str(TranslationServer.translate("Nur in der Bauphase")))
	var gold := w.gold_of(0)
	assert_true(not w.try_sell(0, Vector2i(20, 20)), "Verkauf in der Welle abgelehnt")
	assert_eq(w.gold_of(0), gold)
	assert_true(w.building_at(Vector2i(20, 20)) != null)
	assert_eq(w.events[-1]["reason"], "phase")
	# Wellenende => wieder Bauphase
	for e in w.enemies:
		e.alive = false
	w.note_death()
	w.run(2000)
	w.golds[0] = 1000
	while not w.director.in_build_phase() and not w.is_over():
		for e in w.enemies:
			e.alive = false
		w.note_death()
		w.run(5)
	assert_eq(w.try_build(0, "single", Vector2i(21, 20)), "")
	assert_true(w.try_sell(0, Vector2i(20, 20)))

func test_hud_sell_disabled_in_wave() -> void:
	var w := MazeUtil.default_world(1)
	w.try_build(0, "single", Vector2i(20, 20))
	var b := w.building_at(Vector2i(20, 20))
	assert_true(HudModel.selection(w, b, 0)["sell_enabled"])
	w.director.phase = WaveDirector.PHASE_WAVE
	var info := HudModel.selection(w, b, 0)
	assert_true(info["can_sell"] and not info["sell_enabled"])
	assert_eq(info["sell_text"], str(TranslationServer.translate("Nur in der Bauphase")))

func test_setup_aborts_on_invalid_data() -> void:
	var r := MazeUtil.rules()
	r["players"] = 0
	var w := SimWorld.new(1)
	assert_true(not w.setup(r, MazeUtil.shop()))
	assert_ne(w.data_err, "")
	assert_true(w.map == null and w.director == null and w.entities.is_empty(), "keine halbfertige Welt")
	r = MazeUtil.rules()
	var shop := MazeUtil.shop()
	shop["single"]["cost"] = -5
	w = SimWorld.new(1)
	assert_true(not w.setup(r, shop))
	assert_true(LockstepSession.build_world({"seed": 1, "rules": r, "shop": shop, "players": [0]}) == null)
	assert_true(SimWorld.from_dict(MazeUtil.world(1).to_dict(), r, shop) == null)
	assert_true(MazeUtil.world(1).data_err == "")
