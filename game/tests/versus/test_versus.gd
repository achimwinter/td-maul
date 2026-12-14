extends "res://tests/test_case.gd"
## Versus (ADR-0025): Boards je Spieler, Wellenuhr (Takt nach dem Ersten), Stapeln, Ausscheiden, Wertung, Snapshot.

func _rules(players := 3, lives := 20) -> Dictionary:
	var overlay: Dictionary = Registry.load_json("res://data/versus/rules.json")
	var r := VersusWorld.make_rules(MazeUtil.rules(), overlay)
	r["players"] = players
	r["lives"] = lives
	r["start_gold"] = 100000
	r["versus"]["first_wave_ticks"] = 5
	r["versus"]["next_wave_ticks"] = 20
	r["versus"]["cap_ticks"] = 400
	r["wave"]["cycle"] = ["normal"]
	r["wave"]["boss_every"] = 0
	r["wave"]["air_every"] = 0
	r["wave"]["win_wave"] = 6
	for t in r["enemy_types"]:
		if t["id"] == "normal":
			t["count"] = 1
	return r

func _world(players := 3, lives := 20, seed_value := 4) -> VersusWorld:
	var w := VersusWorld.new(seed_value)
	assert_true(w.setup(_rules(players, lives), MazeUtil.shop()), w.data_err)
	return w

## Board `p` mit vielen Tuermen am Weg: erledigt die Welle schnell.
func _defend(w: VersusWorld, p: int, n := 24) -> void:
	var b := w.board_of(p)
	for k in n:
		var c := MazeUtil.cell_near_path(b, k)
		if c.x >= 0:
			b.try_build(p, "single", c)

func test_overlay_rules_valid() -> void:
	var r := _rules()
	assert_eq(VersusWorld.data_error(r, MazeUtil.shop()), "")
	assert_true(VersusWorld.data_error(MazeUtil.rules(), MazeUtil.shop()) != "", "Maul-Regeln allein sind kein Versus")

func test_boards_share_map_and_have_own_state() -> void:
	var w := _world()
	assert_eq(w.boards.size(), 3)
	assert_eq(w.boards[0].map.fingerprint(), w.boards[2].map.fingerprint(), "gleiche Karte")
	assert_eq(w.boards[1].roster, [1] as Array[int])
	assert_true(not w.boards[0].map.areas_active, "keine Bauzonen im Einzelboard")

func test_commands_route_to_own_board() -> void:
	var w := _world()
	var cell := MazeUtil.cell_near_path(w.boards[1], 0)
	assert_true(w.submit(BuildCommand.make(1, 0, 1, "single", cell)))
	assert_true(not w.submit(BuildCommand.make(7, 0, 1, "single", cell)), "unbekannter Spieler")
	w.step()
	assert_eq(w.boards[1].buildings.size(), 1)
	assert_eq(w.boards[0].buildings.size(), 0)
	assert_eq(w.boards[2].buildings.size(), 0)

func test_first_wave_starts_everywhere_and_building_is_always_allowed() -> void:
	var w := _world()
	w.run(6)
	assert_eq(w.wave_global, 1)
	for b in w.boards:
		assert_eq(b.director.wave, 1)
		assert_true(b.in_build_phase(), "Bauen auch waehrend der Welle")

func test_first_finisher_triggers_countdown_and_laggard_stacks() -> void:
	var w := _world()
	_defend(w, 0)
	w.run(6)
	var guard := 0
	while w.clock_phase != VersusWorld.PHASE_COUNTDOWN and guard < 600:
		w.step()
		guard += 1
	assert_eq(w.clock_phase, VersusWorld.PHASE_COUNTDOWN, "Spieler 0 erledigt Welle 1")
	assert_true(not w.boards[1].enemies.is_empty(), "Spieler 1 hat noch Gegner")
	w.run(21)
	assert_eq(w.wave_global, 2, "Welle 2 nach kurzem Timer bei allen")
	assert_eq(w.boards[1].director.wave, 2)
	assert_true(w.boards[1].enemies.size() >= 2, "Zurueckliegender bekommt Welle 2 obendrauf")

func test_cap_starts_next_wave_without_finisher() -> void:
	var r := _rules(2)
	r["versus"]["cap_ticks"] = 40
	for t in r["enemy_types"]:
		t["speed"] = 100   # sehr langsam: niemand wird fertig
	var w := VersusWorld.new(3)
	assert_true(w.setup(r, MazeUtil.shop()))
	w.run(5 + 40 + 2)
	assert_eq(w.wave_global, 2)

func test_elimination_freezes_board_and_ranks() -> void:
	var r := _rules(3, 1)
	for t in r["enemy_types"]:
		t["speed"] = 20000   # kommt sofort durch
	var w := VersusWorld.new(4)
	assert_true(w.setup(r, MazeUtil.shop()))
	_defend(w, 0)   # Spieler 0 verteidigt, 1 und 2 nicht
	w.run(400)
	assert_true(w.is_eliminated(1) and w.is_eliminated(2), str(w.eliminated))
	var frozen := w.boards[1].tick
	w.run(10)
	assert_eq(w.boards[1].tick, frozen, "ausgeschiedenes Board friert ein")
	assert_true(not w.submit(BuildCommand.make(1, w.tick, 5, "single", Vector2i(20, 20))) or w.boards[1].buildings.is_empty())
	assert_eq(w.ranking()[0], 0, "Ueberlebender ist Erster")
	assert_eq(w.ranking().size(), 3)

func test_last_survivor_ends_match() -> void:
	var r := _rules(2, 1)
	for t in r["enemy_types"]:
		t["speed"] = 20000
	var w := VersusWorld.new(4)
	assert_true(w.setup(r, MazeUtil.shop()))
	_defend(w, 0)
	w.run(600)
	assert_true(w.is_over())
	assert_eq(w.winner(), 0)

func test_solo_versus_ends_on_loss() -> void:
	var r := _rules(1, 1)
	for t in r["enemy_types"]:
		t["speed"] = 20000
	var w := VersusWorld.new(4)
	assert_true(w.setup(r, MazeUtil.shop()))
	w.run(200)
	assert_true(w.is_over())

func test_roster_and_factions() -> void:
	var w := _world(4)
	w.set_roster([3, 1])
	assert_eq(w.players, [1, 3] as Array[int])
	assert_eq(w.boards.size(), 2)
	assert_true(w.set_factions([1, 3], ["elves", "orcs"]))
	assert_eq(w.board_of(3).faction_of(3), "orcs")
	assert_true(not w.set_factions([0], ["elves"]), "Spieler ohne Board")

func test_determinism_and_snapshot() -> void:
	var a := _world()
	var b := _world()
	for w in [a, b]:
		_defend(w, 0, 8)
		w.submit(BuildCommand.make(2, 30, 1, "single", MazeUtil.cell_near_path(w.boards[2], 3)))
		w.run(80)
	assert_eq(a.state_hash(), b.state_hash())
	var c := VersusWorld.from_dict(a.to_dict(), _rules(), MazeUtil.shop())
	assert_true(c != null)
	assert_eq(c.state_hash(), a.state_hash())
	a.run(100)
	c.run(100)
	assert_eq(c.state_hash(), a.state_hash(), "Resync laeuft identisch weiter")

func test_snapshot_rejects_garbage() -> void:
	var a := _world()
	var d := a.to_dict()
	d["boards"].pop_back()
	assert_true(VersusWorld.from_dict(d, _rules(), MazeUtil.shop()) == null)
	var e := a.to_dict()
	e["phase"] = 9
	assert_true(VersusWorld.from_dict(e, _rules(), MazeUtil.shop()) == null)

# --- V4: Relikte je Spieler ---
func _relic_rules(players := 2) -> Dictionary:
	var r := _rules(players)
	r["relics"] = Registry.load_json("res://data/maul/rules.json")["relics"].duplicate(true)
	r["relics"]["every"] = 1
	return r

func _relic_world(bots: Array = []) -> VersusWorld:
	var w := VersusWorld.new(4)
	assert_true(w.setup(_relic_rules(), MazeUtil.shop()), w.data_err)
	w.set_bots(bots)
	_defend(w, 0)
	return w

func _run_until_offer(w: VersusWorld, p: int, max_ticks := 3000) -> void:
	for i in max_ticks:
		if not w.board_of(p).relic_offer.is_empty():
			return
		w.step()

func test_make_rules_keeps_relics_and_boards_offer_independently() -> void:
	var base: Dictionary = Registry.load_json("res://data/maul/rules.json")
	var ov: Dictionary = Registry.load_json("res://data/versus/rules.json")
	assert_true(VersusWorld.make_rules(base, ov).has("relics"))
	var w := _relic_world()
	_run_until_offer(w, 0)
	assert_eq(w.board_of(0).relic_offer.size(), 3)
	assert_true(w.board_of(1).relics.is_empty())

func test_human_picks_relic_only_on_own_board() -> void:
	var w := _relic_world()
	_run_until_offer(w, 0)
	var offer: Array = w.board_of(0).relic_offer.duplicate()
	assert_true(not w.board_of(0).try_pick_relic(1, 0), "fremder Spieler darf nicht waehlen")
	assert_true(w.submit(RelicCommand.make(0, w.tick, 0, 1)))
	w.step()
	w.step()
	assert_eq(w.board_of(0).relics, [offer[1]])
	assert_true(w.board_of(0).relic_offer.is_empty())
	assert_true(w.board_of(1).relics.is_empty(), "das andere Board bleibt unberuehrt")

func test_bot_picks_relic_deterministically() -> void:
	var a := _relic_world([1])
	var b := _relic_world([1])
	_run_until_offer(a, 1)
	_run_until_offer(b, 1)
	a.run(40)
	b.run(40)
	assert_eq(a.board_of(1).relics.size(), 1, "Bot hat gewaehlt")
	assert_eq(a.board_of(1).relics, b.board_of(1).relics)
	assert_eq(a.state_hash(), b.state_hash())

func test_relic_state_in_hash_and_snapshot() -> void:
	var w := _relic_world([1])
	_run_until_offer(w, 0)
	var h := w.state_hash()
	var c := VersusWorld.from_dict(w.to_dict(), _relic_rules(), MazeUtil.shop())
	assert_true(c != null)
	assert_eq(c.state_hash(), h)
	assert_eq(c.board_of(0).relic_offer, w.board_of(0).relic_offer)
	var d := _relic_world([1])
	_run_until_offer(d, 0)
	d.board_of(0).try_pick_relic(0, 0)
	assert_true(d.state_hash() != h, "Relikt-Wahl veraendert den Hash")
