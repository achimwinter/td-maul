extends "res://tests/test_case.gd"
## Lockstep ueber LoopbackTransport: mehrere Sessions im selben Prozess (ohne zwei Godot-Prozesse).

var _rules: Dictionary = Registry.load_json("res://data/maul/rules.json")
var _shop: Dictionary = Registry.load_dir("res://data/maul/shop")

class Rig:
	extends RefCounted
	var hub: LoopbackHub
	var sessions: Array[LockstepSession] = []
	var events: Array = []

func _rig(n_clients: int, latency := 1, jitter := 0, content_override := {}) -> Rig:
	var r := Rig.new()
	r.hub = LoopbackHub.new(11)
	r.hub.latency = latency
	r.hub.jitter = jitter
	var content := ModeRegistry.default_mode().content_hash(_rules, _shop)
	var ts: Array = [r.hub.create_host()]
	for i in n_clients:
		ts.append(r.hub.create_client())
	for i in ts.size():
		var h: int = content_override.get(i, content)
		var s := LockstepSession.new(ts[i], h)
		r.sessions.append(s)
		var idx := i
		s.started.connect(func(info: Dictionary): s.attach_world(LockstepSession.build_world(info)))
		s.desync_detected.connect(func(t: int, p: int): r.events.append(["desync", idx, t, p]))
		s.resynced.connect(func(t: int): r.events.append(["resynced", idx, t]))
		s.failed.connect(func(txt: String): r.events.append(["failed", idx, txt]))
		s.peer_lost.connect(func(p: int): r.events.append(["lost", idx, p]))
	return r

func _pump(r: Rig, n := 12) -> void:
	for i in n:
		r.hub.step()
		for s in r.sessions:
			s.poll()

func _lobby(r: Rig, delay := 4) -> void:
	_pump(r)
	r.sessions[0].host_start(1234, _rules.duplicate(true), _shop, delay)
	_pump(r)

## Treibt alle Sessions bis jede `goal` Ticks erreicht hat. hook(session_index, session) pro Iteration.
func _play(r: Rig, goal: int, hook: Callable = Callable(), max_iter := 20000) -> void:
	var it := 0
	while it < max_iter:
		it += 1
		r.hub.step()
		var done := true
		for i in r.sessions.size():
			var s := r.sessions[i]
			s.poll()
			if s.world == null:
				done = false
				continue
			if hook.is_valid():
				hook.call(i, s)
			if s.world.tick < goal and s.phase != LockstepSession.Phase.FAILED:
				s.try_step()
			if s.world.tick < goal and s.phase != LockstepSession.Phase.FAILED:
				done = false
		if done:
			return

func _buyer(i: int, s: LockstepSession) -> void:
	var w := s.world
	var t := w.tick
	if t % 40 == 3 + i and t > 0:
		var p := s.local_player()
		var cell := MazeUtil.cell_near_path(w, t / 40, p)
		if cell.x >= 0:
			var items: Array = w.shop_items(p)
			s.submit_local(BuildCommand.make(0, 0, 0, items[(t / 40) % items.size()], cell))
			if (t / 40) % 3 == 0:
				var own: Array[Building] = []
				for b in w.buildings:
					if b.alive and b.owner_id == p:
						own.append(b)
				if not own.is_empty():
					s.submit_local(UpgradeCommand.make(0, 0, 0, own[0].cell))
	if t % 200 == 150 + i and w.building_at(Vector2i(5, 5)) == null:
		s.submit_local(SellCommand.make(0, 0, 0, Vector2i(5, 5)))   # wirkungslos (ungueltig), muss trotzdem synchron bleiben

func _assert_same(r: Rig, tick: int) -> void:
	var h0 := r.sessions[0].world.state_hash()
	for s in r.sessions:
		assert_eq(s.world.tick, tick)
		assert_eq(s.world.state_hash(), h0, "gleicher Hash bei Tick %d" % tick)

func test_two_players_identical_hashes() -> void:
	var r := _rig(1, 2)
	_lobby(r)
	assert_eq(r.sessions[0].players, [0, 1] as Array[int])
	assert_eq(r.sessions[1].local_player(), 1)
	_play(r, 700, _buyer)
	_assert_same(r, 700)
	var owners := {}
	for e in r.sessions[0].world.entities:
		if e is Building:
			owners[e.owner_id] = true
	assert_true(owners.has(0) and owners.has(1), "beide Spieler haben gebaut: %s" % str(owners.keys()))
	assert_true(r.events.filter(func(e): return e[0] == "desync" or e[0] == "failed").is_empty())

func test_jitter_and_reordering_tolerated() -> void:
	var r := _rig(1, 2, 4)
	_lobby(r)
	r.hub.keep_order = false
	_play(r, 500, _buyer)
	_assert_same(r, 500)
	assert_true(r.events.filter(func(e): return e[0] == "desync" or e[0] == "failed").is_empty())

func test_three_players_relay_through_host() -> void:
	var r := _rig(2, 1)
	_lobby(r)
	assert_eq(r.sessions[0].players.size(), 3)
	_play(r, 400, _buyer)
	_assert_same(r, 400)

func test_waits_for_slow_peer_instead_of_dropping() -> void:
	var r := _rig(1, 1)
	_lobby(r)
	var host := r.sessions[0]
	for i in 200:   # nur der Host versucht zu laufen, Client wird nicht gepollt
		r.hub.step()
		host.poll()
		host.try_step()
	assert_true(host.world.tick <= host.input_delay, "Host darf nicht weiter als input_delay laufen, war %d" % host.world.tick)
	_play(r, 100)
	_assert_same(r, 100)

func test_hash_mismatch_detected_and_resynced() -> void:
	var r := _rig(1, 2)
	_lobby(r)
	var tampered := [false]
	var hook := func(i: int, s: LockstepSession):
		_buyer(i, s)
		if i == 1 and s.world.tick == 100 and not tampered[0]:
			tampered[0] = true
			s.world.golds[0] += 5   # simulierte Abweichung auf dem Client
	_play(r, 500, hook)
	var kinds := r.events.map(func(e): return e[0])
	assert_true("desync" in kinds, "Abweichung erkannt")
	assert_true("resynced" in kinds, "Snapshot-Resync erfolgt")
	assert_true(not ("failed" in kinds))
	_assert_same(r, 500)

func test_hash_mismatch_aborts_with_message_without_resync() -> void:
	var r := _rig(1, 1)
	for s in r.sessions:
		s.auto_resync = false
	_lobby(r)
	var tampered := [false]
	var hook := func(i: int, s: LockstepSession):
		if i == 1 and s.world.tick == 100 and not tampered[0]:
			tampered[0] = true
			s.world.golds[0] += 1
	_play(r, 300, hook)
	var fails := r.events.filter(func(e): return e[0] == "failed")
	assert_true(fails.size() >= 1, "Abbruch")
	assert_true(str(fails[0][2]).contains("Desync"), str(fails))
	assert_eq(r.sessions[1].phase, LockstepSession.Phase.FAILED)

func test_disconnect_pauses_and_reports() -> void:
	var r := _rig(1, 1)
	_lobby(r)
	_play(r, 100, _buyer)
	r.sessions[1].transport.close()
	_pump(r, 5)
	var before := r.sessions[0].world.tick
	for i in 100:
		_pump(r, 1)
		r.sessions[0].try_step()
	assert_true(r.sessions[0].world.tick <= before + r.sessions[0].input_delay, "Host pausiert nach Abarbeiten der bekannten Eingaben")
	assert_true(r.events.any(func(e): return e[0] == "lost" and e[1] == 0 and e[2] == 1))

func test_version_mismatch_rejected() -> void:
	var r := _rig(1, 1, 0, {1: 12345})
	_pump(r)
	var fails := r.events.filter(func(e): return e[0] == "failed" and e[1] == 1)
	assert_eq(fails.size(), 1)
	assert_eq(r.sessions[0].players, [0] as Array[int])

func test_commands_roundtrip_matches_solo_execution() -> void:
	# Eine Lockstep-Partie mit nur Host-Eingaben == lokale Sim mit denselben Commands zum selben Tick.
	var r := _rig(1, 1)
	_lobby(r, 4)
	var host := r.sessions[0]
	var log := []
	var hook := func(i: int, s: LockstepSession):
		if i == 0 and s.world.tick == 30 and log.is_empty():
			var c := BuildCommand.make(0, 0, 0, "single", MazeUtil.cell_near_path(s.world, 3, 0))
			log.append(c.cell)
			s.submit_local(c)
	_play(r, 200, hook)
	var w := SimWorld.new(1234)
	w.setup(_rules.duplicate(true), _shop)
	w.set_roster([0, 1])   # wie LockstepSession.build_world (Teilnehmer aus dem Handshake)
	w.set_factions([0, 1], ["elves", "elves"])   # Standardfraktion ohne Wahl in der Lobby
	w.submit(BuildCommand.make(0, 30 + host.input_delay, 0, "single", log[0]))
	w.run(200)
	assert_eq(w.state_hash(), host.world.state_hash())
