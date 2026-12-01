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
