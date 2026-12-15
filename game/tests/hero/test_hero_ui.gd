extends "res://tests/test_case.gd"
## Hero Line Wars H2: Modus-Hooks (Menue, Solo-Start), HUD-Modell, Eingabemodell, Solo-Bot (alles ohne Nodes/Controller).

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
	assert_true(not _mode.supports_coop())
	assert_true(not _mode.has_tutorial())
	assert_true(_mode.supports_bots())
	assert_eq(_mode.solo_bots(), 1)
	assert_eq(_mode.solo_bots_max(), 2)
	assert_eq(_mode.faction_caption(), "Held")
	assert_eq(_mode.solo_rules(2), {"players": 3, "team_size": 1})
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
	assert_eq((r2.sim as HeroWorld).players, [0, 1] as Array[int], "Standard: ein Gegner")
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

# --- Solo-Bot ------------------------------------------------------------------------------------

func _play(ticks: int) -> HeroWorld:
	var w := _world(2)
	var bot := HeroSoloBot.new()
	var rejected := 0
	for i in ticks:
		for p in w.players:
			for c in bot.think(w, p):
				assert_true(w.submit(c), "Bot-Command angenommen")
		w.step()
		for e in w.events:
			if e["type"] == "rejected":
				rejected += 1
	assert_true(rejected <= ticks / 100, "Bot-Ablehnungen selten (%d)" % rejected)
	return w

func test_solo_bot_plays_valid_and_deterministic() -> void:
	var a := _play(3000)
	var b := _play(3000)
	assert_eq(a.state_hash(), b.state_hash(), "Bot ist deterministisch")
	for pos in 2:
		assert_true(a.heroes[pos].level > 1 or a.heroes[pos].kills > 0 or not a.units.is_empty(), "es wird gekaempft")
		assert_true(a.heroes[pos].ranks[0] + a.heroes[pos].ranks[1] + a.heroes[pos].ranks[2] + a.heroes[pos].ranks[3] > 0, "Bot lernt Faehigkeiten")
	assert_true(a.income_bonus[0] > 0 or a.income_bonus[1] > 0, "Bot sendet Einheiten")

func test_solo_bot_is_quiet_when_not_due() -> void:
	var w := _world(2)
	var bot := HeroSoloBot.new()
	bot.think(w, 1)
	assert_eq(bot.think(w, 1).size(), 0, "zweiter Aufruf im selben Tick: nichts")
