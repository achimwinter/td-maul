extends "res://tests/test_case.gd"
## Langzeit-Koop-Test (#145): Loopback mit Latenz/Jitter, >= 6000 Ticks mit Gegnern, Kills,
## Build/Sell-Commands von allen Spielern und einem Resync mitten im Spiel.
## Laufzeit-Ziel < 10 s (Release-Build der Sim ist nicht noetig, reine Headless-Laufzeit).

## Regeln der Daten, aber mit sehr viele Leben: die Test-Spieler sind schwach, das Spiel soll nicht vor
## dem Testziel enden (unabhaengig vom Balancing in data/).
var _rules: Dictionary = _long_rules()
var _shop: Dictionary = Registry.load_dir("res://data/maul/shop")

static func _long_rules() -> Dictionary:
	var r: Dictionary = Registry.load_json("res://data/maul/rules.json")
	r["lives"] = 1000000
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
	var content := ModeRegistry.default_mode().content_hash(_rules, _shop)
	var ts: Array = [r.hub.create_host()]
	for i in n_clients:
		ts.append(r.hub.create_client())
	for i in ts.size():
		var s := LockstepSession.new(ts[i], content)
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

## Spielerverhalten: baut neben dem Weg (Maze waechst), verkauft gelegentlich eigene Tuerme.
func _player(i: int, s: LockstepSession) -> void:
	var w := s.world
	var t := w.tick
	if t == 0 or w.is_lost():
		return
	var p := s.local_player()
	if t % 30 == 5 + 3 * i and w.in_build_phase():   # Zug-Mechanik: Hand platzieren, behalten, kombinieren, Steine kaufen
		var cell := MazeUtil.cell_near_path(w, t / 30 + i * 5, p)
		if not w.hands[p].is_empty():
			if cell.x >= 0:
				s.submit_local(BuildCommand.make(0, 0, 0, w.hands[p][0], cell))
		elif not w.drawn[p].is_empty():
			var b := w.get_entity(w.drawn[p][0]) as Building
			if b != null:
				s.submit_local(KeepCommand.make(0, 0, 0, b.cell))
		else:
			var first := {}
			var pair := []
			for b in w.buildings:
				if b.alive and b.owner_id == p and w.next_tier_id(b.def_id) != "":
					if first.has(b.def_id):
						pair = [first[b.def_id], b.cell]
						break
					first[b.def_id] = b.cell
			if pair.size() == 2 and t % 60 == 5 + 3 * i:
				s.submit_local(CombineCommand.make(0, 0, 0, pair[0], pair[1]))
			elif cell.x >= 0:
				s.submit_local(BuildCommand.make(0, 0, 0, "stone", cell))
	if t % 2500 == 1400 + 11 * i:
		for b in w.buildings:
			if b.owner_id == s.local_player():
				s.submit_local(SellCommand.make(0, 0, 0, b.cell))
				break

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
	var tamper_tick := [0]
	var hook := func(i: int, s: LockstepSession):
		if i == 1 and s.world.tick >= 3000 and not tampered[0] and s.world.enemy_count() > 0:   # erst mit Gegnern auf dem Feld
			tampered[0] = true
			tamper_tick[0] = s.world.tick
			enemies_at_tamper[0] = s.world.enemy_count()
			s.world.golds[0] += 5   # simulierte Abweichung auf dem Client mitten im Spiel (mit Gegnern)
	var t0 := Time.get_ticks_msec()
	_play(r, 6500, hook)
	var w := r.sessions[0].world
	var kinds := _kinds(r)
	assert_true("desync" in kinds, "Abweichung erkannt")
	assert_true("resynced" in kinds, "Resync erfolgt")
	assert_true(not ("failed" in kinds), str(r.events))
	var resync: Array = r.events.filter(func(e): return e[0] == "resynced")[0]
	assert_true(resync[2] >= tamper_tick[0] and resync[2] < tamper_tick[0] + 200, "Resync kurz nach der Manipulation: %s" % str(resync))
	assert_true(enemies_at_tamper[0] > 0, "Snapshot enthaelt Gegner (%d)" % enemies_at_tamper[0])
	_same(r, 6500)
	# Das Spiel war wirklich "voll": Kills, Tuerme, beide Spieler haben gebaut.
	assert_true(w.kills >= 12, "Kills: %d" % w.kills)
	var owners := {}
	for b in w.buildings:
		owners[b.owner_id] = true
	assert_true(owners.has(0) and owners.has(1), "beide haben gebaut")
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
