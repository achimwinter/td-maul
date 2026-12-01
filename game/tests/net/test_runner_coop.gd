extends "res://tests/test_case.gd"
## LevelRunner im Koop (TickSource): zwei Runner + zwei Sessions ueber Loopback, ohne Szenenbaum.

func _pump(hub: LoopbackHub, a: LockstepSession, b: LockstepSession, n: int) -> void:
	for i in n:
		hub.step()
		a.poll()
		b.poll()

func test_two_runners_in_lockstep_and_speed_locked() -> void:
	var rules: Dictionary = Registry.load_json("res://data/maul/rules.json")
	var shop: Dictionary = Registry.load_dir("res://data/maul/shop")
	rules["start_gold"] = 500
	var hub := LoopbackHub.new(3)
	var content := ModeRegistry.default_mode().content_hash(rules, shop)
	var th := hub.create_host()
	var tc := hub.create_client()
	var sh := LockstepSession.new(th, content)
	var sc := LockstepSession.new(tc, content)
	var rh := LevelRunner.new()
	var rc := LevelRunner.new()
	sh.started.connect(func(info): rh.start_coop(sh, LockstepSession.build_world(info)))
	sc.started.connect(func(info): rc.start_coop(sc, LockstepSession.build_world(info)))
	_pump(hub, sh, sc, 12)
	assert_true(sh.host_start(99, rules, shop, 4))
	_pump(hub, sh, sc, 12)
	assert_true((rh.sim as SimWorld) != null and (rc.sim as SimWorld) != null)
	assert_eq(rc.local_player, 1)
	rh.speed = 3
	assert_eq(rh.speed, 1, "Koop: Geschwindigkeit fix")
	var cell := MazeUtil.cell_near_path((rh.sim as SimWorld), 2, 0)
	var cell2 := MazeUtil.cell_near_path((rc.sim as SimWorld), 5, 1)
	var n := 0
	while (rh.sim as SimWorld).tick < 300 and n < 5000:
		n += 1
		_pump(hub, sh, sc, 1)
		if n == 40:
			MaulActions.build(rh, "stone", cell)
			MaulActions.build(rc, "stone", cell2)
		rh._process(LevelRunner.TICK_DT)
		rc._process(LevelRunner.TICK_DT)
	assert_true((rh.sim as SimWorld).tick >= 300)
	while (rh.sim as SimWorld).tick != (rc.sim as SimWorld).tick and n < 6000:
		n += 1
		_pump(hub, sh, sc, 1)
		if (rh.sim as SimWorld).tick < (rc.sim as SimWorld).tick:
			rh._process(LevelRunner.TICK_DT)
		else:
			rc._process(LevelRunner.TICK_DT)
	assert_eq((rh.sim as SimWorld).tick, (rc.sim as SimWorld).tick)
	assert_eq((rh.sim as SimWorld).state_hash(), (rc.sim as SimWorld).state_hash())
	var owners := {}
	for e in (rh.sim as SimWorld).entities:
		if e is Building:
			owners[e.owner_id] = true
	assert_eq(owners.size(), 2, "beide Spieler haben gebaut")
	rh.free()
	rc.free()

func test_solo_runner_unchanged() -> void:
	var r := LevelRunner.new()
	r.start(5)
	assert_true(not r.tick_source.is_networked())
	r.speed = 3
	assert_eq(r.speed, 3)
	for i in 50:
		r._process(LevelRunner.TICK_DT)
	assert_true((r.sim as SimWorld).tick >= 100, "3x: %d" % (r.sim as SimWorld).tick)
	r.free()

## Budget-Spam und ehrliche Klicks im Koop: die Sim lehnt Ueberschuss ab (Missbrauchsschutz), die eigene Session verteilt
## Klick-Boeen aber ueber mehrere Ticks (kein "budget" bei normalen Klicks, auch bei 8 Aktionen in einem Frame).
func test_coop_click_burst_is_spread_but_spam_is_budgeted() -> void:
	var rules: Dictionary = Registry.load_json("res://data/maul/rules.json")
	var shop: Dictionary = Registry.load_dir("res://data/maul/shop")
	rules["start_gold"] = 5000
	var hub := LoopbackHub.new(3)
	var content := ModeRegistry.default_mode().content_hash(rules, shop)
	var th := hub.create_host()
	var tc := hub.create_client()
	var sh := LockstepSession.new(th, content)
	var sc := LockstepSession.new(tc, content)
	var rh := LevelRunner.new()
	var rc := LevelRunner.new()
	sh.started.connect(func(info): rh.start_coop(sh, LockstepSession.build_world(info)))
	sc.started.connect(func(info): rc.start_coop(sc, LockstepSession.build_world(info)))
	_pump(hub, sh, sc, 12)
	assert_true(sh.host_start(99, rules, shop, 4))
	_pump(hub, sh, sc, 12)
	var wh := rh.sim as SimWorld
	# 8 ehrliche Klicks (Steine auf eigener Flaeche, weit auseinander) in einem Frame
	var cells: Array[Vector2i] = []
	for y in wh.map.height:
		for x in wh.map.width:
			var c := Vector2i(x, y)
			var far := true
			for o in cells:
				if absi(o.x - c.x) + absi(o.y - c.y) < 4:
					far = false
			if far and cells.size() < 8 and wh.preview_build(0, "stone", c, true) == "":
				cells.append(c)
	assert_eq(cells.size(), 8)
	for c in cells:
		MaulActions.build(rh, "stone", c)
	var budget := 0
	for i in 400:
		_pump(hub, sh, sc, 1)
		rh._process(LevelRunner.TICK_DT)
		rc._process(LevelRunner.TICK_DT)
		for ev in rh.sim.events:
			if ev.get("reason", "") == "budget":
				budget += 1
	assert_eq(budget, 0, "ehrliche Klick-Boe wird verteilt statt abgelehnt")
	assert_eq(wh.buildings.size(), 8)
	# Spam am Sender vorbei (unverteilt direkt in die Sim): Budget greift weiter
	var w2 := MazeUtil.world(1)
	for i in 6:
		w2.submit(BuildCommand.make(0, 0, i, "stone", Vector2i(20 + 3 * i, 20)))
	w2.step()
	var rej := w2.events.filter(func(e): return e.get("reason", "") == "budget")
	assert_eq(rej.size(), 6 - SimWorld.MAX_FIELD_OPS_PER_TICK, "Spam wird weiter budgetiert")
	rh.free()
	rc.free()
