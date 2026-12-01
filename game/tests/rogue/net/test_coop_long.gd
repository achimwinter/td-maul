extends "res://tests/test_case.gd"
## Langzeit-Koop-Test (#145): Loopback mit Latenz/Jitter, >= 6000 Ticks mit Gegnern, Kills, Level-ups,
## Buy/Upgrade/ChooseLevelUp-Commands von allen Spielern und einem Resync mitten im Spiel.
## Laufzeit-Ziel < 10 s (Release-Build der Sim ist nicht noetig, reine Headless-Laufzeit).

## Regeln der Daten, aber mit sehr viel Basis-HP: die Test-Spieler sind schwach, das Spiel soll nicht vor
## dem Testziel enden (unabhaengig vom Balancing in data/).
var _rules: Dictionary = _long_rules()
var _shop: Dictionary = Registry.load_dir("res://data/rogue/shop")

static func _long_rules() -> Dictionary:
	var r: Dictionary = Registry.load_json("res://data/rogue/rules.json")
	r["base_hp"] = 1000000
	return r

class Rig:
	extends RefCounted
	var hub: LoopbackHub
	var sessions: Array[LockstepSession] = []
	var events: Array = []

func _rig(n_clients: int, latency: int, jitter: int) -> Rig:
	var r := Rig.new()
	r.hub = LoopbackHub.new(23)
	r.hub.latency = latency
	r.hub.jitter = jitter
	var content := RogueTestUtil.content_hash(_rules, _shop)
	var ts: Array = [r.hub.create_host()]
	for i in n_clients:
		ts.append(r.hub.create_client())
	for i in ts.size():
		var s := LockstepSession.new(ts[i], content, RogueTestUtil.mode())
		r.sessions.append(s)
		var idx := i
		s.started.connect(func(info: Dictionary): s.attach_world(LockstepSession.build_world(info)))
		s.desync_detected.connect(func(t: int, p: int): r.events.append(["desync", idx, t, p]))
		s.resynced.connect(func(t: int): r.events.append(["resynced", idx, t]))
		s.failed.connect(func(txt: String): r.events.append(["failed", idx, txt]))
	return r

func _start(r: Rig) -> void:
	for i in 12:
		r.hub.step()
		for s in r.sessions:
			s.poll()
	r.sessions[0].host_start(4321, _rules.duplicate(true), _shop, 4)
	for i in 12:
		r.hub.step()
		for s in r.sessions:
			s.poll()

## Spielerverhalten: baut entlang der Strassen, upgradet eigene Gebaeude, waehlt Level-ups.
func _player(i: int, s: LockstepSession) -> void:
	var w := s.world
	var t := w.tick
	if t == 0 or w.is_lost():
		return
	if t % 60 == 5 + 7 * i:
		var road: Array = w.map.roads[i % w.map.roads.size()]
		var ri := mini(6 + (t / 60) % 40, road.size() - 3)
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if w.can_build_at(road[ri] + d):
				s.submit_local(RogueBuyCommand.make(0, 0, 0, ["single", "area", "gold_gen", "exp_gen"][(t / 60 + i) % 4], road[ri] + d))
				break
	if t % 90 == 40 + 11 * i:
		for b in w.buildings:
			if b.owner_id == s.local_player() and b.level < 4:
				s.submit_local(RogueUpgradeCommand.make(0, 0, 0, b.id, ["power", "range", "cooldown"][b.level % 3]))
				break
	if t % 50 == 20 + i and not w.pending_choices.is_empty():
		s.submit_local(RogueChooseLevelUpCommand.make(0, 0, 0, (t / 50 + i) % 3))

func _play(r: Rig, goal: int, hook: Callable = Callable()) -> void:
	var it := 0
	while it < 200000:
		it += 1
		r.hub.step()
		var done := true
		for i in r.sessions.size():
			var s := r.sessions[i]
			s.poll()
			if s.world == null or s.phase == LockstepSession.Phase.FAILED:
				continue
			_player(i, s)
			if hook.is_valid():
				hook.call(i, s)
			if s.world.tick < goal:
				s.try_step()
			if s.world.tick < goal:
				done = false
		if done:
			return

func _same(r: Rig, tick: int) -> void:
	var h0 := r.sessions[0].world.state_hash()
	for s in r.sessions:
		assert_eq(s.world.tick, tick)
		assert_eq(s.world.state_hash(), h0, "gleicher Hash bei Tick %d" % tick)

func _kinds(r: Rig) -> Array:
	return r.events.map(func(e): return e[0])

func test_two_players_long_game_with_resync() -> void:
	var r := _rig(1, 2, 1)
	_start(r)
	var tampered := [false]
	var enemies_at_tamper := [0]
	var hook := func(i: int, s: LockstepSession):
		if i == 1 and s.world.tick == 3000 and not tampered[0]:
			tampered[0] = true
			enemies_at_tamper[0] = s.world.enemy_count()
			s.world.gold += 5   # simulierte Abweichung auf dem Client mitten im Spiel (mit Gegnern)
	var t0 := Time.get_ticks_msec()
	_play(r, 6500, hook)
	var w := r.sessions[0].world
	var kinds := _kinds(r)
	assert_true("desync" in kinds, "Abweichung erkannt")
	assert_true("resynced" in kinds, "Resync erfolgt")
	assert_true(not ("failed" in kinds), str(r.events))
	var resync: Array = r.events.filter(func(e): return e[0] == "resynced")[0]
	assert_true(resync[2] >= 3000 and resync[2] < 3200, "Resync kurz nach der Manipulation: %s" % str(resync))
	assert_true(enemies_at_tamper[0] > 0, "Snapshot enthaelt Gegner (%d)" % enemies_at_tamper[0])
	_same(r, 6500)
	# Das Spiel war wirklich "voll": Kills, Level-ups, Upgrades, beide Spieler haben gebaut.
	assert_true(w.kills >= 20, "Kills: %d" % w.kills)
	assert_true(w.level >= 3, "Level: %d" % w.level)
	var owners := {}
	var upgraded := false
	for b in w.buildings:
		owners[b.owner_id] = true
		upgraded = upgraded or b.level > 0
	assert_true(owners.has(0) and owners.has(1), "beide haben gebaut")
	assert_true(upgraded, "Upgrades kamen an")
	assert_true(not w.dmg_bonus.is_empty() or w.gold_per_sec > 0 or w.exp_per_sec > 0, "Level-up-Wahlen kamen an")
	assert_true(w.enemy_count() > 0 or w.kills > 0)
	print("    [coop_long] ", Time.get_ticks_msec() - t0, " ms")
	assert_true(Time.get_ticks_msec() - t0 < 10000, "Laufzeit unter 10 s")

func test_three_players_long_game_stays_in_sync() -> void:
	var r := _rig(2, 1, 2)
	_start(r)
	assert_eq(r.sessions[0].players.size(), 3)
	var t0 := Time.get_ticks_msec()
	_play(r, 6000)
	assert_true(r.events.is_empty(), str(r.events))
	_same(r, 6000)
	assert_true(r.sessions[0].world.kills >= 20, "Kills: %d" % r.sessions[0].world.kills)
	print("    [coop_long] ", Time.get_ticks_msec() - t0, " ms")
	assert_true(Time.get_ticks_msec() - t0 < 10000, "Laufzeit unter 10 s")
