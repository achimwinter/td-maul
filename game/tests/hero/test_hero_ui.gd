extends "res://tests/test_case.gd"
## Hero Line Wars H2: Modus-Hooks (Menue, Solo-Start), HUD-Modell, Eingabemodell, Sim-Bot (alles ohne Nodes/Controller).

var _mode: GameMode = ModeRegistry.get_mode("hero_lines")

func _world(players := 2, team_size := 1) -> HeroWorld:
	var r: Dictionary = _mode.load_rules()
	r.merge(_mode.solo_rules(players - 1), true)
	r["team_size"] = team_size
	r["players"] = players
	var w := HeroWorld.new(5)
	assert_true(w.setup(r, _mode.load_shop()), w.data_err)
	var ids: Array = range(players)
	w.set_roster(ids)
	w.set_factions(ids, _mode.resolve_factions(ids, {0: "ranger"}, r))
	return w

# --- Modus-Hooks ---------------------------------------------------------------------------------

func test_mode_hooks() -> void:
	assert_true(_mode.in_menu())
	assert_true(_mode.supports_coop())
	assert_true(not _mode.has_tutorial())
	assert_true(_mode.supports_bots())
	assert_eq(_mode.solo_bots(), 3)
	assert_eq(_mode.solo_bots_max(), 3)
	assert_eq(_mode.min_participants(), 2)
	assert_eq(_mode.faction_caption(), "Held")
	assert_eq(_mode.solo_rules(2), {"players": 3, "team_size": 1})
	assert_eq(_mode.solo_rules(3), {"players": 4, "team_size": 2})
	assert_eq(_mode.solo_rules(1), {"players": 2, "team_size": 2})
	var maul := ModeRegistry.get_mode("maul")
	assert_true(maul.supports_coop() and maul.has_tutorial() and maul.solo_bots_max() == 3 and maul.solo_rules(2).is_empty())
	assert_eq(maul.faction_caption(), "Fraktion")
	## Controller/View/HUD nicht hier laden: sie brauchen die Autoloads (Settings), die `-s` nicht hat (siehe UEBERGABE).

func test_solo_start_uses_solo_rules() -> void:
	var runner := LevelRunner.new()
	runner.mode = _mode
	assert_true(runner.start(11, {}, "paladin", 2))
	var w := runner.sim as HeroWorld
	assert_true(w != null)
	assert_eq(w.players, [0, 1, 2] as Array[int])
	assert_eq(w.team_count(), 3)
	assert_eq(w.team_size, 1)
	assert_eq(w.hero_ids[w.hero_of(0).def_idx], "paladin")
	runner.free()
	var r2 := LevelRunner.new()
	r2.mode = _mode
	assert_true(r2.start(11))
	var w2 := r2.sim as HeroWorld
	assert_eq(w2.players, [0, 1, 2, 3] as Array[int], "Standard: 3 Computerspieler (2 gegen 2)")
	assert_eq(w2.bots, [1, 2, 3] as Array[int])
	assert_eq(w2.team_count(), 2)
	assert_eq(w2.team_of(0), w2.team_of(1), "Mensch mit KI-Mitspieler")
	assert_true(w2.team_of(2) != w2.team_of(0))
	r2.free()

func test_rejection_of_reports_own_actions() -> void:
	var ev := {"type": "rejected", "player": 0, "what": "cast", "reason": "mana"}
	assert_eq(_mode.rejection_of(ev, 0)["reason"], "cast:mana")
	assert_true(_mode.rejection_of(ev, 1).is_empty())
	assert_true(_mode.rejection_of({"type": "unit_killed", "player": 0}, 0).is_empty())
	for code in ["cast:mana", "cast:cooldown", "cast:rank", "cast:range", "cast:dead", "move:dead", "learn:points", "learn:level", "learn:max",
			"send:gold", "send:queue", "send:target", "upgrade:gold", "upgrade:max", "send:eliminated"]:
		assert_true(HeroHudModel.reject_text(code) != "", code)

# --- HUD-Modell ----------------------------------------------------------------------------------

func test_hud_model_basics() -> void:
	var w := _world(3)
	assert_eq(HeroHudModel.secs(1), 1)
	assert_eq(HeroHudModel.secs(40), 2)
	assert_eq(HeroHudModel.tiles(600), "6")
	assert_eq(HeroHudModel.tiles(250), "2,5")
	var lines := HeroHudModel.team_lines(w, 0)
	assert_eq(lines.size(), 3)
	assert_true(lines[0]["own"] and not lines[1]["own"])
	assert_eq(HeroHudModel.targets(w, 0), [1, 2] as Array[int])
	assert_eq(HeroHudModel.fix_target(w, 0, 2), 2)
	assert_eq(HeroHudModel.fix_target(w, 0, 0), 1, "eigenes Team ist kein Ziel")
	assert_eq(HeroHudModel.over_state(w, 0), "")
	var order := HeroHudModel.unit_order(w)
	assert_eq(order.size(), 8)
	assert_eq(order[0], "scout")
	assert_eq(order[7], "titan")

func test_hero_and_ability_state() -> void:
	var w := _world()
	var st := HeroHudModel.hero_state(w, 0)
	assert_true(st["alive"])
	assert_eq(st["level"], 1)
	assert_eq(st["xp_pm"], 0)
	assert_eq(st["points"], 1)
	assert_eq(st["hp"], st["hp_max"])
	var a0 := HeroHudModel.ability_state(w, 0, 0)
	assert_eq(a0["rank"], 0)
	assert_true(a0["can_learn"], "Level 1, ein Punkt")
	assert_true(not a0["ready"])
	var a3 := HeroHudModel.ability_state(w, 0, 3)
	assert_true(not a3["can_learn"], "Ultimate braucht Stufe 6")
	assert_true(w.try_learn(0, 0))
	a0 = HeroHudModel.ability_state(w, 0, 0)
	assert_eq(a0["rank"], 1)
	assert_true(a0["ready"], "Mana voll, keine Abklingzeit")
	assert_true(a0["needs_target"])
	assert_true(a0["tip"].length() > 10)
	# XP-Anzeige: halbe Strecke bis Stufe 2
	w.heroes[0].xp = 30
	assert_eq(HeroHudModel.hero_state(w, 0)["xp_pm"], 500)
	w.heroes[0].alive = false
	w.heroes[0].respawn_left = 41
	assert_eq(HeroHudModel.hero_state(w, 0)["respawn_s"], 3)

func test_unit_and_upgrade_state() -> void:
	var w := _world()
	var s := HeroHudModel.unit_state(w, 0, "scout", 1, 1)
	assert_true(s["enabled"] and s["affordable"])
	assert_eq(s["cost"], 10)
	var big := HeroHudModel.unit_state(w, 0, "titan", 1, 1)
	assert_true(not big["enabled"] and not big["affordable"], "Titan 400 Gold, Startgold 100")
	assert_true(big["why"] != "")
	var own := HeroHudModel.unit_state(w, 0, "scout", 1, 0)
	assert_true(not own["enabled"], "eigene Lane ist kein Ziel")
	var x10 := HeroHudModel.unit_state(w, 0, "scout", 10, 1)
	assert_eq(x10["cost"], 100)
	assert_true(x10["enabled"])
	var u := HeroHudModel.upgrade_state(w, 0, "up_income")
	assert_eq(u["level"], 0)
	assert_eq(u["cost"], 100)
	assert_true(u["enabled"])
	w.golds[0] = 5000
	for i in 5:
		assert_true(w.try_upgrade(0, "up_income"))
	var m := HeroHudModel.upgrade_state(w, 0, "up_income")
	assert_true(m["maxed"] and not m["enabled"])
	for id in w.upgrade_ids:
		assert_true(HeroHudModel.upgrade_effect(w.shop_defs[id]) != "", id)

func test_over_state() -> void:
	var w := _world()
	w.team_lives[1] = 0
	w.step()
	assert_true(w.is_over())
	assert_eq(HeroHudModel.over_state(w, 0), "win")
	assert_eq(HeroHudModel.over_state(w, 1), "lose")
	assert_true(HeroHudModel.over_stats(w, 0) != "")

# --- Eingabemodell -------------------------------------------------------------------------------

func test_input_ability_press() -> void:
	var w := _world()
	assert_eq(HeroInputModel.ability_press(w, 0, 0, -1)["action"], "none", "nicht gelernt")
	assert_true(w.try_learn(0, 0))   # Pfeilhagel (Zielgebiet)
	assert_eq(HeroInputModel.ability_press(w, 0, 0, -1)["action"], "arm")
	assert_eq(HeroInputModel.ability_press(w, 0, 0, 0)["action"], "disarm")
	assert_eq(HeroInputModel.ability_press(w, 0, 9, -1)["action"], "none")
	w.heroes[0].mana = 0
	assert_eq(HeroInputModel.ability_press(w, 0, 0, -1)["action"], "none", "kein Mana")
	w.heroes[0].mana = 100
	assert_true(w.try_learn(0, 1) == false, "nur ein Punkt")
	w.heroes[0].points = 1
	assert_true(w.try_learn(0, 1))   # Schnellfeuer (Staerkung): sofort
	assert_eq(HeroInputModel.ability_press(w, 0, 1, -1)["action"], "cast")
	w.heroes[0].alive = false
	assert_eq(HeroInputModel.ability_press(w, 0, 1, -1)["action"], "none")

func test_input_world_click() -> void:
	var w := _world()
	var h := w.heroes[0]
	var c := HeroInputModel.world_click(w, 0, -1, 1500, 1800, false)
	assert_eq(c["action"], "move")
	assert_eq(c["x"], 1500)
	assert_eq(HeroInputModel.world_click(w, 0, -1, 1500, 1800, true)["action"], "move", "Rechtsklick bewegt")
	assert_eq(HeroInputModel.world_click(w, 0, -1, w.map.team_dx(1) + 500, 1800, false)["action"], "none", "fremde Zone")
	assert_true(HeroInputModel.in_own_zone(w, 0, 0, 0))
	assert_true(not HeroInputModel.in_own_zone(w, 0, -1, 0))
	# Zielfaehigkeit: nur in Reichweite
	assert_true(w.try_learn(0, 0))
	var far := HeroInputModel.world_click(w, 0, 0, h.x + 5000, h.y, false)
	assert_eq(far["action"], "none")
	assert_true(far["toast"] != "")
	var near := HeroInputModel.world_click(w, 0, 0, h.x + 300, h.y, false)
	assert_eq(near["action"], "cast")
	assert_eq(near["x"], h.x + 300)
	assert_eq(HeroInputModel.world_click(w, 0, 0, h.x, h.y, true)["action"], "disarm")
	# Commands aus den Aktionen fuehren in der Sim zu den erwarteten Zustaenden
	assert_true(w.submit(CastAbilityCommand.make(0, w.tick, 1, 0, near["x"], near["y"])))
	w.step()
	assert_true(w.heroes[0].cds[0] > 0, "Faehigkeit wirkte")

func test_input_learn() -> void:
	var w := _world()
	assert_eq(HeroInputModel.learn_press(w, 0, 0)["action"], "learn")
	assert_eq(HeroInputModel.learn_press(w, 0, 3)["action"], "none", "Ultimate noch gesperrt")
	w.heroes[0].points = 0
	assert_eq(HeroInputModel.learn_press(w, 0, 0)["action"], "none")

# --- Sim-Bot ------------------------------------------------------------------------------------

func _bot_world(humans := 1, bots := 1, team_size := 2) -> HeroWorld:
	var n := humans + bots
	var r: Dictionary = _mode.load_rules()
	r["team_size"] = team_size
	r["players"] = n
	var w := HeroWorld.new(5)
	assert_true(w.setup(r, _mode.load_shop()), w.data_err)
	var ids: Array = range(n)
	w.set_roster(ids)
	w.set_bots(ids.slice(humans))
	w.set_factions(ids, _mode.resolve_factions(ids, {}, r))
	return w

func _play(w: HeroWorld, ticks: int) -> int:
	var rejected := 0
	for i in ticks:
		w.step()
		for e in w.events:
			if e["type"] == "rejected":
				rejected += 1
	return rejected

func test_sim_bot_plays_valid_and_deterministic() -> void:
	var a := _bot_world(0, 2)
	var b := _bot_world(0, 2)
	var rej := _play(a, 3000)
	_play(b, 3000)
	assert_true(rej <= 30, "Bot-Ablehnungen selten (%d)" % rej)
	assert_eq(a.state_hash(), b.state_hash(), "Bot ist deterministisch")
	for pos in 2:
		assert_true(a.heroes[pos].level > 1 or a.heroes[pos].kills > 0 or not a.units.is_empty(), "es wird gekaempft")
		assert_true(a.heroes[pos].ranks[0] + a.heroes[pos].ranks[1] + a.heroes[pos].ranks[2] + a.heroes[pos].ranks[3] > 0, "Bot lernt Faehigkeiten")
	assert_true(a.income_bonus[0] > 0 or a.income_bonus[1] > 0, "Bot sendet Einheiten")
	assert_true(a.bot_rounds[0] > 0 and a.bot_rounds[1] > 0, "Bot-Zustand zaehlt")

func test_sim_bot_state_in_hash_and_snapshot() -> void:
	var w := _bot_world(1, 3)
	_play(w, 1500)
	var h := w.state_hash()
	var c := HeroWorld.from_dict(w.to_dict(), w.rules, w.shop_defs)
	assert_true(c != null)
	assert_eq(c.state_hash(), h, "Snapshot traegt Bots und Runden")
	assert_eq(c.bots, w.bots)
	_play(w, 600)
	_play(c, 600)
	assert_eq(c.state_hash(), w.state_hash(), "nach Resync weiter synchron")
	var bad := w.to_dict()
	bad["bots"] = [9]
	assert_true(HeroWorld.from_dict(bad, w.rules, w.shop_defs) == null)
	bad = w.to_dict()
	bad["bot_rounds"][0] = 5   # Mensch mit Bot-Runden
	assert_true(HeroWorld.from_dict(bad, w.rules, w.shop_defs) == null)
	bad = w.to_dict()
	bad.erase("bot_rounds")
	assert_true(HeroWorld.from_dict(bad, w.rules, w.shop_defs) == null)

func test_team_assignment() -> void:
	assert_eq(HeroWorld.assign_teams([0, 1, 2, 3], [2, 3], 2, 3), [0, 0, 1, 1] as Array[int], "Menschen zusammen, Bots zusammen")
	assert_eq(HeroWorld.assign_teams([0, 1, 2, 3], [1, 3], 2, 3), [0, 1, 0, 1] as Array[int], "Menschen 0+2 vs Bots 1+3")
	assert_eq(HeroWorld.assign_teams([0, 1], [], 2, 3), [0, 1] as Array[int], "zwei Spieler = zwei Teams")
	assert_eq(HeroWorld.assign_teams([0, 1, 2], [], 2, 3), [0, 0, 1] as Array[int])
	assert_eq(HeroWorld.assign_teams([0, 1, 2], [], 1, 3), [0, 1, 2] as Array[int])
	assert_eq(HeroWorld.assign_teams([0, 1, 2, 3], [1, 2, 3], 2, 3), [0, 0, 1, 1] as Array[int], "Mensch + Bot gegen 2 Bots")
	var w := _bot_world(2, 2)
	assert_eq(w.team_count(), 2)
	assert_eq(w.team_of(0), w.team_of(1))
	assert_eq(w.lane_of_pos(0), 0)
	assert_eq(w.lane_of_pos(1), 1)
	assert_eq(w.lane_of_pos(2), 0)
	# Helden stehen in der Zone des eigenen Teams (Bots umgeordnet)
	for pos in 4:
		assert_true(w._hero_valid(pos))
