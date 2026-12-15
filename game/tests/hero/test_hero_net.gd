extends "res://tests/test_case.gd"
## Hero Line Wars H3 (ADR-0026): Lobby (Bots, Heldenwahl, Teams), Start-Info, Lockstep ueber Loopback, Hash-Vergleich,
## Resync per Snapshot, Handshake-Pruefungen. Menschen schicken Commands, Bots laufen in der Sim.

var _mode: GameMode = ModeRegistry.get_mode("hero_lines")
var _rules: Dictionary = _mode.load_rules()
var _shop: Dictionary = _mode.load_shop()

class Rig:
	extends RefCounted
	var hub: LoopbackHub
	var sessions: Array[LockstepSession] = []
	var events: Array = []

func _rig(n_clients: int, latency := 0, jitter := 0) -> Rig:
	var r := Rig.new()
	r.hub = LoopbackHub.new(31)
	r.hub.latency = latency
	r.hub.jitter = jitter
	var content := _mode.content_hash(_rules, _shop)
	var ts: Array = [r.hub.create_host()]
	for i in n_clients:
		ts.append(r.hub.create_client())
	for i in ts.size():
		var s := LockstepSession.new(ts[i], content, _mode)
		r.sessions.append(s)
		var idx := i
		s.started.connect(func(info: Dictionary): s.attach_world(LockstepSession.build_world(info, _mode)))
		s.desync_detected.connect(func(t: int, p: int): r.events.append(["desync", idx, t, p]))
		s.resynced.connect(func(t: int): r.events.append(["resynced", idx, t]))
		s.failed.connect(func(txt: String): r.events.append(["failed", idx, txt]))
	return r

func _pump(r: Rig, n := 12) -> void:
	for i in n:
		r.hub.step()
		for s in r.sessions:
			s.poll()

func _start(r: Rig, bots: int) -> bool:
	_pump(r)
	if bots > 0:
		r.sessions[0].set_bot_count(bots)
	_pump(r)
	var ok := r.sessions[0].host_start(77, _rules.duplicate(true), _shop, 4)
	_pump(r)
	return ok

## Menschen steuern ihren Helden: Fertigkeiten lernen, Einheiten senden, Verbessern, Held bewegen/zaubern.
func _human(s: LockstepSession) -> void:
	var w := s.world as HeroWorld
	var t := w.tick
	var p := s.local_player()
	if t == 0 or w.is_over():
		return
	var h := w.hero_of(p)
	if t % 50 == 3 + p:
		s.submit_local(LearnAbilityCommand.make(0, 0, 0, t / 50 % 4))
	if t % 40 == 5 + 3 * p:
		for q in w.players:
			if w.team_of(q) != w.team_of(p):
				s.submit_local(BuyUnitCommand.make(0, 0, 0, w.unit_ids[(t / 40) % w.unit_ids.size()], 1, q))
				break
	if t % 400 == 11 + p:
		s.submit_local(BuyUpgradeCommand.make(0, 0, 0, w.upgrade_ids[(t / 400) % w.upgrade_ids.size()]))
	if t % 30 == 7:
		s.submit_local(MoveHeroCommand.make(0, 0, 0, h.x + ((t / 30) % 5 - 2) * 150, h.y + 200))
	if t % 60 == 9 + p:
		s.submit_local(CastAbilityCommand.make(0, 0, 0, (t / 60) % 4, h.x, h.y))

func _play(r: Rig, goal: int, hook: Callable = Callable()) -> void:
	var it := 0
	while it < 100000:
		it += 1
		r.hub.step()
		var done := true
		for i in r.sessions.size():
			var s := r.sessions[i]
			s.poll()
			if s.world == null or s.phase == LockstepSession.Phase.FAILED:
				continue
			_human(s)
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

# --- Lobby / Start -------------------------------------------------------------------------------

func test_lobby_two_humans_two_bots_form_teams() -> void:
	var r := _rig(1)
	_pump(r)
	assert_eq(r.sessions[0].set_bot_count(5), 2, "2 Mitspieler + 2 Bots = Maximum 4")
	assert_true(r.sessions[0].set_faction("paladin"))
	assert_true(r.sessions[1].set_faction("archmage"))
	_pump(r)
	assert_eq(r.sessions[1].bot_count, 2, "Client sieht die Bots")
	assert_true(r.sessions[0].host_start(77, _rules.duplicate(true), _shop, 4))
	_pump(r)
	for s in r.sessions:
		var w := s.world as HeroWorld
		assert_true(w != null)
		assert_eq(w.players, [0, 1, 2, 3] as Array[int])
		assert_eq(w.bots, [2, 3] as Array[int])
		assert_eq(w.team_count(), 2)
		assert_true(w.team_of(0) == w.team_of(1) and w.team_of(2) == w.team_of(3) and w.team_of(0) != w.team_of(2), "Menschen gegen Bots")
		assert_eq(w.hero_ids[w.hero_of(0).def_idx], "paladin")
		assert_eq(w.hero_ids[w.hero_of(1).def_idx], "archmage")
	_same(r, 0)
	assert_eq(r.events, [])

func test_lobby_hint_shows_teams() -> void:
	assert_eq(_mode.lobby_hint(2, 2, _rules), "Team 1: 2 Spieler · Team 2: 2 Bots")
	assert_eq(_mode.lobby_hint(1, 1, _rules), "Team 1: 1 Spieler · Team 2: 1 Bots")
	assert_eq(_mode.lobby_hint(1, 0, _rules), "")
	assert_eq(ModeRegistry.get_mode("maul").lobby_hint(2, 0, _rules), "")

func test_three_humans_one_bot() -> void:
	var r := _rig(2)
	assert_true(_start(r, 1))
	var w := r.sessions[2].world as HeroWorld
	assert_eq(w.players, [0, 1, 2, 3] as Array[int])
	assert_eq(w.bots, [3] as Array[int])
	assert_eq(w.team_of(0), w.team_of(1))
	assert_eq(w.team_of(2), w.team_of(3), "dritter Mensch mit dem Bot")
	_play(r, 600)
	assert_eq(r.events, [])
	_same(r, 600)

func test_start_needs_two_participants() -> void:
	var hub := LoopbackHub.new(3)
	var host := LockstepSession.new(hub.create_host(), _mode.content_hash(_rules, _shop), _mode)
	assert_true(not host.host_start(1, _rules.duplicate(true), _shop, 4), "allein ohne Gegner")
	assert_eq(host.set_bot_count(1), 1)
	assert_true(host.host_start(1, _rules.duplicate(true), _shop, 4), "Mensch + Bot")

func test_start_info_validation() -> void:
	var good := {"rules": _rules, "players": [0, 1], "bots": [2, 3], "factions": ["ranger", "paladin", "archmage", "blademaster"]}
	assert_eq(_mode.start_info_error(good), "")
	var f: Dictionary = good.duplicate()
	f["factions"] = ["ranger", "paladin"]
	assert_true(_mode.start_info_error(f) != "", "Faktionen muessen players + bots abdecken")
	f = good.duplicate()
	f["bots"] = "x"
	assert_true(_mode.start_info_error(f) != "")
	f = {"rules": _rules, "players": [0], "bots": []}
	assert_true(_mode.start_info_error(f) != "", "ein Teilnehmer reicht nicht")
	f = {"rules": _rules, "players": [0, 1, 2, 3, 4, 5, 6], "bots": []}
	assert_true(_mode.start_info_error(f) != "", "zu viele Teilnehmer")

func test_mode_mismatch_is_rejected_in_hero_lobby() -> void:
	var hub := LoopbackHub.new(3)
	var host := LockstepSession.new(hub.create_host(), _mode.content_hash(_rules, _shop), _mode)
	var maul := ModeRegistry.get_mode("maul")
	var client := LockstepSession.new(hub.create_client(), maul.content_hash(maul.load_rules(), maul.load_shop()), maul)
	var failed := [""]
	client.failed.connect(func(t: String): failed[0] = t)
	for i in 12:
		hub.step()
		host.poll()
		client.poll()
	assert_true(failed[0] != "" or client.phase == LockstepSession.Phase.FAILED, "anderer Modus wird abgelehnt")
	assert_true(_mode.content_hash(_rules, _shop) != maul.content_hash(maul.load_rules(), maul.load_shop()))

# --- Lockstep ------------------------------------------------------------------------------------

func test_two_humans_two_bots_stay_in_sync() -> void:
	var r := _rig(1, 2, 1)
	assert_true(_start(r, 2))
	_play(r, 1500)
	assert_eq(r.events, [], "kein Desync, kein Fehler")
	_same(r, 1500)
	var w := r.sessions[0].world as HeroWorld
	assert_true(w.income_bonus[0] > 0 and w.income_bonus[1] > 0, "Menschen senden")
	assert_true(w.bot_rounds[2] > 0 and w.bot_rounds[3] > 0, "Bots spielen in der Sim")

func test_long_game_with_resync_after_tamper() -> void:
	_rules["team_lives"] = 100000   # das Spiel soll nicht vor dem Testziel enden
	var r := _rig(1, 2, 1)
	assert_true(_start(r, 2))
	_rules = _mode.load_rules()
	var tampered := [false]
	var tamper_tick := [0]
	var hook := func(i: int, s: LockstepSession):
		var w := s.world as HeroWorld
		if i == 1 and w.tick >= 800 and not tampered[0] and not w.units.is_empty():   # mit Einheiten auf der Lane
			tampered[0] = true
			tamper_tick[0] = w.tick
			w.golds[0] += 5
	_play(r, 2400, hook)
	var kinds: Array = r.events.map(func(e): return e[0])
	assert_true(tampered[0], "Manipulation erfolgte")
	assert_true("desync" in kinds, "Abweichung erkannt")
	assert_true("resynced" in kinds, "Resync erfolgt")
	assert_true(not ("failed" in kinds), str(r.events))
	_same(r, 2400)
	var w := r.sessions[0].world as HeroWorld
	assert_true(w.bots.size() == 2 and w.bot_rounds[2] > 0, "Bot-Zustand ueberlebt den Resync")

func test_resync_corrects_bot_state_tamper() -> void:
	var r := _rig(1, 1, 0)
	assert_true(_start(r, 2))
	var tampered := [false]
	var hook := func(i: int, s: LockstepSession):
		var w := s.world as HeroWorld
		if i == 1 and w.tick >= 500 and not tampered[0]:
			tampered[0] = true
			w.bot_rounds[2] += 1   # Bot-Entscheidung weicht ab: der Hash muss es merken
	_play(r, 1600, hook)
	var kinds: Array = r.events.map(func(e): return e[0])
	assert_true("desync" in kinds and "resynced" in kinds, "Bot-Zustand ist Teil des Hashs: %s" % str(kinds))
	_same(r, 1600)

func test_game_ends_identically_on_all_peers() -> void:
	_rules["team_lives"] = 4
	var r := _rig(1)
	assert_true(_start(r, 2))
	var it := 0
	while it < 30000 and not (r.sessions[0].world as HeroWorld).is_over():
		it += 1
		r.hub.step()
		for s in r.sessions:
			s.poll()
			_human(s)
			s.try_step()
	_rules = _mode.load_rules()
	var w0 := r.sessions[0].world as HeroWorld
	var w1 := r.sessions[1].world as HeroWorld
	assert_true(w0.is_over(), "Spiel endet (Tick %d)" % w0.tick)
	for i in 40:   # Nachlauf, damit der Client dieselbe Welt erreicht
		r.hub.step()
		for s in r.sessions:
			s.poll()
			s.try_step()
	assert_eq(w1.is_over(), true)
	assert_eq(w1.winner_team(), w0.winner_team())
	assert_eq(w1.ranking(), w0.ranking())
	assert_eq(w1.state_hash(), w0.state_hash())
	assert_eq(r.events, [])
