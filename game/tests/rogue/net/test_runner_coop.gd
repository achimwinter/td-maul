extends "res://tests/test_case.gd"
## LevelRunner im Koop (TickSource): zwei Runner + zwei Sessions ueber Loopback, ohne Szenenbaum.

func _pump(hub: LoopbackHub, a: LockstepSession, b: LockstepSession, n: int) -> void:
	for i in n:
		hub.step()
		a.poll()
		b.poll()

func _cell_beside(w: RogueSimWorld, road: int, idx: int) -> Vector2i:
	var c: Vector2i = w.map.roads[road][idx] + Vector2i(1, 0)
	if not w.can_build_at(c):
		c = w.map.roads[road][idx] + Vector2i(-1, 0)
	return c

func test_two_runners_in_lockstep_and_speed_locked() -> void:
	var rules: Dictionary = Registry.load_json("res://data/rogue/rules.json")
	var shop: Dictionary = Registry.load_dir("res://data/rogue/shop")
	rules["start_gold"] = 500
	var hub := LoopbackHub.new(3)
	var content := RogueTestUtil.content_hash(rules, shop)
	var th := hub.create_host()
	var tc := hub.create_client()
	var sh := LockstepSession.new(th, content, RogueTestUtil.mode())
	var sc := LockstepSession.new(tc, content, RogueTestUtil.mode())
	var rh := RogueTestUtil.runner()
	var rc := RogueTestUtil.runner()
	sh.started.connect(func(info): rh.start_coop(sh, LockstepSession.build_world(info)))
	sc.started.connect(func(info): rc.start_coop(sc, LockstepSession.build_world(info)))
	_pump(hub, sh, sc, 12)
	assert_true(sh.host_start(99, rules, shop, 4))
	_pump(hub, sh, sc, 12)
	assert_true((rh.sim as RogueSimWorld) != null and (rc.sim as RogueSimWorld) != null)
	assert_eq(rc.local_player, 1)
	rh.speed = 3
	assert_eq(rh.speed, 1, "Koop: Geschwindigkeit fix")
	var cell := _cell_beside((rh.sim as RogueSimWorld), 0, 10)
	var cell2 := _cell_beside((rc.sim as RogueSimWorld), 1, 10)
	var n := 0
	while (rh.sim as RogueSimWorld).tick < 300 and n < 5000:
		n += 1
		_pump(hub, sh, sc, 1)
		if n == 40:
			RogueActions.buy(rh, "single", cell)
			RogueActions.buy(rc, "area", cell2)
		rh._process(LevelRunner.TICK_DT)
		rc._process(LevelRunner.TICK_DT)
	assert_true((rh.sim as RogueSimWorld).tick >= 300)
	while (rh.sim as RogueSimWorld).tick != (rc.sim as RogueSimWorld).tick and n < 6000:
		n += 1
		_pump(hub, sh, sc, 1)
		if (rh.sim as RogueSimWorld).tick < (rc.sim as RogueSimWorld).tick:
			rh._process(LevelRunner.TICK_DT)
		else:
			rc._process(LevelRunner.TICK_DT)
	assert_eq((rh.sim as RogueSimWorld).tick, (rc.sim as RogueSimWorld).tick)
	assert_eq((rh.sim as RogueSimWorld).state_hash(), (rc.sim as RogueSimWorld).state_hash())
	var owners := {}
	for e in (rh.sim as RogueSimWorld).entities:
		if e is RogueBuilding:
			owners[e.owner_id] = true
	assert_eq(owners.size(), 2, "beide Spieler haben gebaut")
	rh.free()
	rc.free()

func test_solo_runner_unchanged() -> void:
	var r := RogueTestUtil.runner()
	r.start(5)
	assert_true(not r.tick_source.is_networked())
	r.speed = 3
	assert_eq(r.speed, 3)
	for i in 50:
		r._process(LevelRunner.TICK_DT)
	assert_true((r.sim as RogueSimWorld).tick >= 100, "3x: %d" % (r.sim as RogueSimWorld).tick)
	r.free()
