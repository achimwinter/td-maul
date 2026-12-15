extends "res://tests/test_case.gd"
## Hero Line Wars H1 (ADR-0026): Sim headless. Geometrie, Einkommen, Senden, Einheiten auf der Lane, Held (Bewegen, Angriff,
## XP/Level, Faehigkeiten, Tod/Respawn), Team-Leben, Sieg, Hash/Snapshot.

var _mode: GameMode = ModeRegistry.get_mode("hero_lines")
var _rules: Dictionary = _mode.load_rules()
var _shop: Dictionary = _mode.load_shop()

func _world(seed_value := 3, players := 4) -> HeroWorld:
	var r: Dictionary = _rules.duplicate(true)
	r["players"] = players
	var w := HeroWorld.new(seed_value)
	assert_true(w.setup(r, _shop), w.data_err)
	w.set_factions(range(players).map(func(i): return i), ["paladin", "blademaster", "archmage", "ranger", "paladin", "ranger"].slice(0, players))
	return w

## Helden der Spieler `ps` ausschalten (kein Angriff, keine Ablenkung): tot mit sehr langem Respawn.
func _kill_heroes(w: HeroWorld, ps: Array) -> void:
	for p in ps:
		var h := w.hero_of(p)
		h.alive = false
		h.hp = 0
		h.respawn_left = 1000000

func _send(w: HeroWorld, p: int, unit: String, n: int, target: int) -> void:
	assert_true(w.submit(BuyUnitCommand.make(p, w.tick, 1, unit, n, target)))

func _event(w: HeroWorld, type: String, key := "", value = null) -> Dictionary:
	for e in w.events:
		if e["type"] == type and (key == "" or e.get(key) == value):
			return e
	return {}

# --- Daten / Modus -------------------------------------------------------------------------------

func test_mode_data_valid() -> void:
	assert_true(_mode != null and _mode.in_menu())   # seit H2 mit Darstellung im Menue
	assert_true(not _mode.supports_coop(), "Koop erst in H3")
	assert_eq(_mode.data_error(_rules, _shop), "")
	for k in _mode.rules_required_keys():
		assert_true(_rules.has(k), k)
	var maul := ModeRegistry.get_mode("maul")
	assert_ne(_mode.content_hash(_rules, _shop), maul.content_hash(maul.load_rules(), maul.load_shop()))
	assert_eq(_mode.command_type_names(), ["hero_buy_unit", "hero_cast", "hero_learn", "hero_move", "hero_upgrade"] as Array[String])

func test_menu_shows_all_modes() -> void:
	for id in ["maul", "versus", "rogue", "hero_lines"]:
		assert_true(ModeRegistry.get_mode(id).in_menu(), id)

func test_data_validation_rejects_broken_data() -> void:
	var r: Dictionary = _rules.duplicate(true)
	r["map"]["lanes"][0][1] = [5, 18]   # schraege Strecke
	assert_true(HeroWorld.data_error(r, _shop) != "")
	r = _rules.duplicate(true)
	r["players"] = 7
	assert_true(HeroWorld.data_error(r, _shop) != "")
	r = _rules.duplicate(true)
	r["hero"]["xp"] = [60, 50, 300, 500, 760, 1080, 1480, 1960, 2520]
	assert_true(HeroWorld.data_error(r, _shop) != "", "XP muss aufsteigen")
	var s: Dictionary = _shop.duplicate(true)
	s["paladin"]["abilities"].pop_back()
	assert_true(HeroWorld.data_error(_rules, s) != "")
	s = _shop.duplicate(true)
	s["scout"]["speed"] = 0
	assert_true(HeroWorld.data_error(_rules, s) != "")
	s = _shop.duplicate(true)
	s["up_income"]["stat"] = "damage"
	assert_true(HeroWorld.data_error(_rules, s) != "")

func test_no_floats_in_data() -> void:
	assert_eq(Registry.find_non_int(_rules), "")
	assert_eq(Registry.find_non_int(_shop), "")

func test_geometry() -> void:
	var w := _world()
	assert_eq(w.map.lane_count(), 2)
	assert_eq(w.map.lane_len[0], 5400)   # 44 + 10 Kacheln
	assert_eq(w.map.lane_len[1], 5400)
	assert_eq(w.map.point_at(0, 0), Vector2i(400, 200))
	assert_eq(w.map.point_at(0, 1600), Vector2i(400, 1800))
	assert_eq(w.map.point_at(0, 1700), Vector2i(500, 1800))
	assert_eq(w.map.point_at(0, 4400), Vector2i(2600, 2400), "Zusammenfuehrung")
	assert_eq(w.map.point_at(1, 4400), Vector2i(2600, 2400), "beide Lanes treffen sich")
	assert_eq(w.map.point_at(0, 99999), Vector2i(3600, 2400), "Ende = Basis")
	assert_eq(w.team_count(), 2)
	assert_eq(w.team_of(0), 0)
	assert_eq(w.team_of(1), 0)
	assert_eq(w.team_of(2), 1)
	assert_eq(w.hero_of(2).x, 2600 + 4400, "Zone von Team 1 ist verschoben")

func test_isqrt() -> void:
	for n in [0, 1, 2, 3, 4, 15, 16, 17, 99, 100, 1000000, 123456789, 1 << 40]:
		var r := HeroMath.isqrt(n)
		assert_true(r * r <= n and (r + 1) * (r + 1) > n, "isqrt(%d)" % n)

# --- Einkommen / Senden --------------------------------------------------------------------------

func test_income_paid_every_interval() -> void:
	var w := _world()
	assert_eq(w.gold_of(0), 100)
	w.run(200)
	assert_eq(w.gold_of(0), 100, "erst im Tick 200")
	w.run(1)
	assert_eq(w.gold_of(0), 108)
	assert_eq(w.gold_of(3), 108)

func test_send_costs_gold_and_raises_income() -> void:
	var w := _world()
	_send(w, 0, "soldier", 3, 2)
	w.step()
	assert_eq(w.gold_of(0), 100 - 75)
	assert_eq(w.income_of(0), 8 + 6)
	assert_eq(w.income_of(1), 8)
	assert_ne(_event(w, "units_sent"), {})
	w.run(200)
	assert_eq(w.gold_of(0), 25 + 14, "hoeheres Einkommen wirkt")

func test_send_rejections() -> void:
	var w := _world()
	assert_true(not w.try_send(0, "soldier", 1, 1), "eigenes Team")
	assert_eq(_event(w, "rejected", "reason", "target")["what"], "send")
	assert_true(not w.try_send(0, "soldier", 1, 9), "unbekannter Spieler")
	assert_true(not w.try_send(0, "gibt_es_nicht", 1, 2))
	assert_true(not w.try_send(0, "scout", 21, 2), "mehr als max_send")
	assert_true(not w.try_send(0, "titan", 1, 2), "zu teuer")
	assert_eq(_event(w, "rejected", "reason", "gold")["what"], "send")
	w.golds[0] = 100000
	for i in 3:
		assert_true(w.try_send(0, "scout", 20, 2))
	assert_true(not w.try_send(0, "scout", 1, 2) and w.queues[2].size() / 2 == 60, "Warteschlange voll")
	assert_eq(w.gold_of(0), 100000 - 600)

func test_units_spawn_in_order_and_walk_the_lane() -> void:
	var w := _world()
	_kill_heroes(w, [2, 3])
	_send(w, 0, "scout", 3, 2)
	w.step()   # Tick 0: Befehl + erster Spawn
	assert_eq(w.units.size(), 1)
	var u := w.units[0]
	assert_eq(u.owner, 0)
	assert_eq(u.target, 2)
	assert_eq(u.team, 1)
	assert_eq(u.x, 400 + 4400, "Lane 0 von Spieler 2 in Zone 1")
	w.run(10)
	assert_eq(w.units.size(), 2, "ein Spawn alle 10 Ticks")
	assert_true(w.units[0].d > w.units[1].d, "aeltere Einheit liegt vorn")
	# Lane des zweiten Spielers im Team (Spieler 3) = Lane 1
	_send(w, 1, "scout", 1, 3)
	w.step()
	var found := false
	for x in w.units:
		if x.target == 3:
			found = true
			assert_eq(x.y, 4600 - 18, "Lane 1 startet unten (ein Schritt im Spawn-Tick)")
	assert_true(found)

func test_leaking_units_cost_team_lives() -> void:
	var w := _world()
	_kill_heroes(w, [2, 3])
	_send(w, 0, "knight", 1, 2)
	w.run(5400 / 12 + 12)   # Ritter: Tempo 12, 450 Ticks Weg
	assert_eq(w.units.size(), 0)
	assert_eq(w.team_lives[1], 40 - 2)
	assert_eq(w.team_lives[0], 40)

# --- Held ----------------------------------------------------------------------------------------

func test_hero_moves_clamped_to_own_zone() -> void:
	var w := _world()
	var h := w.hero_of(0)
	assert_eq(Vector2i(h.x, h.y), Vector2i(2600, 2400))
	assert_true(w.submit(MoveHeroCommand.make(0, 0, 1, 2600, 1000)))
	w.run(2)
	assert_eq(h.y, 2400 - 20 * 2, "Paladin: 20 Zentikacheln je Tick")
	w.run(80)
	assert_eq(Vector2i(h.x, h.y), Vector2i(2600, 1000), "Ziel exakt erreicht")
	assert_true(not h.moving)
	w.try_move(0, -5000, 99999)
	assert_eq(h.mx, 0)
	assert_eq(h.my, 4800, "in die Zone geklemmt")
	w.try_move(2, -5000, 0)
	assert_eq(w.hero_of(2).mx, 4400, "Zone von Team 1 beginnt bei x = 4400")
	var diag := _world()
	diag.try_move(0, 0, 0)
	diag.run(400)
	assert_eq(Vector2i(diag.hero_of(0).x, diag.hero_of(0).y), Vector2i(0, 0), "schraege Bewegung kommt an")

func test_hero_kills_unit_and_levels_up() -> void:
	var w := _world()
	_kill_heroes(w, [3])   # Waldlaeuferin aus
	_send(w, 0, "scout", 1, 2)
	var gold := w.gold_of(2)
	w.run(400)
	assert_eq(w.units.size(), 0, "Einheit getoetet oder durchgekommen")
	assert_eq(w.team_lives[1], 40, "Held hat sie abgefangen")
	assert_eq(w.hero_of(2).kills, 1)
	assert_eq(w.gold_of(2), gold + 2 + 8, "Kopfgeld 2 + ein Einkommen")
	assert_eq(w.hero_of(2).xp, 4)
	# XP-Schwelle: 60 fuer Level 2 -> Held-Werte und Fertigkeitspunkt
	var h := w.hero_of(2)
	var hp0 := h.hp
	var max0 := w.hero_max_hp(2)
	w._add_xp(2, 56)
	assert_eq(h.level, 2)
	assert_eq(h.points, 2, "1 Startpunkt + 1 pro Level")
	assert_eq(w.hero_max_hp(2), max0 + 75)
	assert_eq(h.hp, hp0 + 75)
	w._add_xp(2, 100000)
	assert_eq(h.level, 10, "Maximallevel")
	assert_eq(h.points, 10)

func test_learn_rules() -> void:
	var w := _world()
	var h := w.hero_of(0)   # Paladin
	assert_true(w.try_learn(0, 0))
	assert_eq(h.ranks[0], 1)
	assert_true(not w.try_learn(0, 0), "keine Punkte")
	assert_eq(_event(w, "rejected", "reason", "points")["what"], "learn")
	h.points = 5
	assert_true(not w.try_learn(0, 0), "Rang 2 erst ab Level 3")
	assert_eq(_event(w, "rejected", "reason", "level")["what"], "learn")
	assert_true(not w.try_learn(0, 3), "Ultimate erst ab Level 6")
	h.level = 3
	assert_true(w.try_learn(0, 0))
	h.level = 5
	assert_true(w.try_learn(0, 0))
	assert_true(not w.try_learn(0, 0), "max. Rang 3")
	assert_eq(_event(w, "rejected", "reason", "max")["what"], "learn")
	h.level = 6
	assert_true(w.try_learn(0, 3))
	assert_true(not w.try_learn(0, 3), "Ult-Rang 2 erst ab Level 9")
	h.level = 9
	assert_true(w.try_learn(0, 3))
	assert_true(not w.try_learn(0, 7), "ungueltiger Index")

func test_cast_blast_damages_and_stuns() -> void:
	var w := _world()
	w.golds[2] = 1000
	_send(w, 2, "soldier", 2, 0)   # Einheiten laufen auf Lane 0 des Teams 0 (Verteidiger: Paladin p0)
	w.run(5)
	var h := w.hero_of(0)   # Paladin, Hammer = Index 1 (Zielgebiet, Reichweite 600)
	var u := w.units[0]
	h.x = u.x + 200
	h.y = u.y
	assert_true(not w.try_cast(0, 1, u.x, u.y), "nicht gelernt")
	assert_eq(_event(w, "rejected", "reason", "rank")["what"], "cast")
	w.try_learn(0, 1)
	assert_true(not w.try_cast(0, 0, 0, 0), "Heiliges Licht nicht gelernt")
	var mana := h.mana
	var hp := u.hp
	assert_true(w.try_cast(0, 1, u.x, u.y))
	assert_eq(h.mana, mana - 40)
	assert_eq(u.hp, hp - 60, "Faehigkeitsschaden ignoriert Ruestung")
	assert_eq(u.stun_until, w.tick + 30)
	assert_true(not w.try_cast(0, 1, u.x, u.y), "Abklingzeit")
	assert_eq(_event(w, "rejected", "reason", "cooldown")["what"], "cast")
	var d0 := u.d
	w.run(10)
	assert_eq(u.d, d0, "betaeubt: bleibt stehen")
	h.cds[1] = 0
	assert_true(not w.try_cast(0, 1, u.x + 1000, u.y), "ausser Reichweite")
	assert_eq(_event(w, "rejected", "reason", "range")["what"], "cast")
	h.mana = 0
	assert_true(not w.try_cast(0, 1, u.x, u.y))
	assert_eq(_event(w, "rejected", "reason", "mana")["what"], "cast")

func test_cast_nova_kills_and_credits_caster() -> void:
	var w := _world()
	_send(w, 2, "scout", 1, 1)   # Lane 1 des Teams 0 (Verteidiger: Klingentaenzer p1)
	w.run(3)
	var h := w.hero_of(1)   # Wirbelwind = Index 0 (Nova, Radius 220, 50 Schaden)
	var u := w.units[0]
	h.x = u.x + 100
	h.y = u.y
	u.hp = 10
	w.try_learn(1, 0)
	var gold := w.gold_of(1)
	assert_true(w.try_cast(1, 0, 0, 0))
	assert_true(not u.alive, "50 Schaden toeten den Spaeher")
	assert_eq(w.gold_of(1), gold + 2)
	assert_eq(h.kills, 1)
	assert_eq(h.xp, 4)

func test_slow_halves_speed() -> void:
	var w := _world()
	w.set_factions([0], ["archmage"])
	w.golds[2] = 1000
	_send(w, 2, "soldier", 1, 0)
	w.run(3)
	var h := w.hero_of(0)   # Frostnova = Index 1 (Nova, Radius 250, 50 % langsamer fuer 80 Ticks)
	var u := w.units[0]
	h.x = u.x + 200
	h.y = u.y
	w.try_learn(0, 1)
	assert_true(w.try_cast(0, 1, 0, 0))
	assert_eq(u.slow_pm, 500)
	assert_eq(u.slow_until, w.tick + 80)
	var d0 := u.d
	w.step()
	assert_eq(u.d - d0, 7, "Soldat: Tempo 14, halbiert")
	w.run(80)
	var d1 := u.d
	w.step()
	assert_eq(u.d - d1, 14, "Verlangsamung abgelaufen")

func test_buff_and_passives() -> void:
	var w := _world()
	var h := w.hero_of(1)   # Klingentaenzer: Klingentanz (Index 2), Kritischer Schlag (Index 1)
	h.points = 5
	h.level = 5
	assert_eq(w.hero_attack_cd(1), 20)
	w.try_learn(1, 2)
	assert_true(w.try_cast(1, 2, 0, 0))
	assert_eq(w.hero_attack_cd(1), 20 * 1000 / 1300, "+30 % Angriffstempo")
	assert_eq(h.buff_until, w.tick + 140)
	w.run(141)
	assert_eq(w.hero_attack_cd(1), 20, "Staerkung abgelaufen")
	var base := w.hero_damage(1)
	assert_eq(base, 30 + 4 * 4, "Level 5")
	w.try_learn(1, 1)
	assert_eq(w._passive_sum(1, "crit_every"), 5)
	# Paladin: Aura erhoeht Ruestung
	var a := w.hero_armor(0)
	w.hero_of(0).points = 1
	w.try_learn(0, 2)
	assert_eq(w.hero_armor(0), a + 1)

func test_divine_shield_blocks_damage() -> void:
	var w := _world()
	var h := w.hero_of(0)
	h.level = 6
	h.points = 1
	w.try_learn(0, 3)
	assert_true(w.try_cast(0, 3, 0, 0))
	assert_true(w.hero_invulnerable(0))
	var hp := h.hp
	w._damage_hero(0, 500)
	assert_eq(h.hp, hp)
	w.run(101)
	assert_true(not w.hero_invulnerable(0))
	hp = h.hp
	w._damage_hero(0, 5)
	assert_eq(h.hp, hp - 5)

func test_hero_dies_and_respawns() -> void:
	var w := _world()
	var h := w.hero_of(2)
	h.level = 3
	h.moving = false
	w._damage_hero(2, 100000)
	assert_true(not h.alive)
	assert_eq(h.respawn_left, 200 + 60 * 3)
	assert_ne(_event(w, "hero_died"), {})
	assert_true(not w.try_move(2, 1, 1), "tot: keine Bewegung")
	assert_eq(_event(w, "rejected", "reason", "dead")["what"], "move")
	assert_true(not w.try_cast(2, 0, 0, 0))
	w.run(200 + 60 * 3 - 1)
	assert_true(not h.alive)
	w.run(1)
	assert_true(h.alive)
	assert_eq(h.hp, w.hero_max_hp(2), "volles Leben")
	assert_eq(Vector2i(h.x, h.y), Vector2i(2600 + 4400, 2400), "an der Zusammenfuehrung")

func test_units_attack_heroes_in_range() -> void:
	var w := _world()
	_kill_heroes(w, [3])
	_send(w, 0, "soldier", 1, 2)
	w.run(3)
	var u := w.units[0]
	var h := w.hero_of(2)
	h.x = u.x
	h.y = u.y + 50
	var hp := h.hp
	w.run(30)
	assert_true(h.hp < hp, "Soldat greift den Helden an")
	assert_true(u.d < 100, "und bleibt stehen")

# --- Upgrades ------------------------------------------------------------------------------------

func test_upgrades() -> void:
	var w := _world()
	w.golds[0] = 1000
	assert_true(w.try_upgrade(0, "up_hero_damage"))
	assert_eq(w.gold_of(0), 940)
	assert_eq(w.upgrade_level(0, "up_hero_damage"), 1)
	assert_eq(w.hero_damage(0), 26 + 4)
	assert_true(w.try_upgrade(0, "up_hero_armor"))
	assert_eq(w.hero_armor(0), 3 + 1)
	var hp := w.hero_max_hp(0)
	assert_true(w.try_upgrade(0, "up_hero_life"))
	assert_eq(w.hero_max_hp(0), hp + 120)
	assert_eq(w.hero_of(0).hp, hp + 120)
	assert_true(w.try_upgrade(0, "up_income"))
	assert_eq(w.income_of(0), 10)
	w.golds[0] = 100000
	for i in 4:
		assert_true(w.try_upgrade(0, "up_unit_life"))
	assert_true(w.try_upgrade(0, "up_unit_life"))
	assert_true(not w.try_upgrade(0, "up_unit_life"), "max. 5 Stufen")
	assert_eq(_event(w, "rejected", "reason", "max")["what"], "upgrade")
	assert_true(not w.try_upgrade(0, "nix"))
	w.golds[1] = 5
	assert_true(not w.try_upgrade(1, "up_hero_damage"))
	assert_eq(_event(w, "rejected", "reason", "gold")["what"], "upgrade")
	# Truppen-Upgrades wirken auf kuenftig gesendete Einheiten des Absenders
	_kill_heroes(w, [2, 3])
	_send(w, 0, "soldier", 1, 2)
	w.step()
	assert_eq(w.units[0].hp_max, 150 * 1500 / 1000, "+50 % HP nach 5 Stufen")

# --- Spielende -----------------------------------------------------------------------------------

func test_team_elimination_and_winner() -> void:
	var w := _world()
	_kill_heroes(w, [2, 3])
	w.team_lives[1] = 2
	w.golds[0] = 10000
	_send(w, 0, "knight", 1, 2)
	_send(w, 1, "scout", 1, 3)
	w.run(600)
	assert_eq(w.team_lives[1], 0)
	assert_eq(w.eliminated_teams, [1] as Array[int])
	assert_true(w.is_over())
	assert_eq(w.winner_team(), 0)
	assert_eq(w.ranking(), [0, 1] as Array[int])
	assert_eq(w.units.size(), 0, "Einheiten des ausgeschiedenen Teams verschwinden")
	var t := w.tick
	w.step()
	assert_eq(w.tick, t, "nach dem Ende keine weiteren Ticks")
	assert_true(not w.try_move(2, 0, 0))
	assert_eq(_event(w, "rejected", "reason", "eliminated")["what"], "move")

func test_single_team_never_ends() -> void:
	var w := _world(3, 2)
	w.run(50)
	assert_true(not w.is_over())
	assert_eq(w.winner_team(), -1)

func test_three_teams_last_team_wins() -> void:
	var r: Dictionary = _rules.duplicate(true)
	r["players"] = 6
	var w := HeroWorld.new(1)
	assert_true(w.setup(r, _shop), w.data_err)
	assert_eq(w.team_count(), 3)
	assert_eq(w.hero_of(4).x, 2600 + 2 * 4400)
	w._eliminate(1)
	assert_true(not w.is_over())
	w._eliminate(2)
	assert_true(w.is_over())
	assert_eq(w.winner_team(), 0)
	assert_eq(w.ranking(), [0, 2, 1] as Array[int])
	assert_true(not w.try_send(0, "scout", 1, 2) , "Ziel in ausgeschiedenem Team")

# --- Netz-Befehle / Hash / Snapshot --------------------------------------------------------------

func test_commands_roundtrip_through_wire() -> void:
	var cmds: Array[Command] = [MoveHeroCommand.make(1, 5, 2, 1200, 900), CastAbilityCommand.make(1, 5, 3, 1, 700, 800),
		LearnAbilityCommand.make(1, 6, 1, 2), BuyUnitCommand.make(1, 6, 2, "mage", 4, 3), BuyUpgradeCommand.make(1, 7, 1, "up_income")]
	for c in cmds:
		var back := Command.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
		assert_true(back != null, c.type_name())
		if back != null:
			assert_eq(back.to_dict(), c.to_dict(), c.type_name())
	assert_true(Command.from_dict({"t": "hero_cast", "p": 0, "k": 0, "s": 0, "i": 9, "x": 0, "y": 0}) == null, "Index ausser Bereich")
	assert_true(Command.from_dict({"t": "hero_buy_unit", "p": 0, "k": 0, "s": 0, "u": "scout", "n": 0, "to": 1}) == null, "Anzahl 0")
	assert_true(Command.from_dict({"t": "hero_move", "p": 0, "k": 0, "s": 0, "x": "a", "y": 0}) == null)
	assert_true(Command.from_dict({"t": "build", "p": 0, "k": 0, "s": 0}) == null, "Maul-Command unbekannt")

func test_submit_rules() -> void:
	var w := _world()
	w.run(3)
	assert_true(not w.submit(MoveHeroCommand.make(0, 1, 1, 0, 0)), "Vergangenheit")
	assert_true(w.submit(MoveHeroCommand.make(0, 3, 1, 0, 0)))
	assert_true(not w.submit(MoveHeroCommand.make(0, 3, 1, 5, 5)), "Duplikat")
	assert_true(not w.submit(MoveHeroCommand.make(9, 3, 1, 0, 0)), "unbekannter Spieler")

func _script(w: HeroWorld, ticks: int) -> void:
	for t in ticks:
		match t:
			0:
				w.submit(BuyUnitCommand.make(0, t, 1, "soldier", 4, 2))
				w.submit(BuyUnitCommand.make(3, t, 1, "scout", 3, 0))
				w.submit(MoveHeroCommand.make(2, t, 1, 7000, 1800))
			30:
				w.submit(LearnAbilityCommand.make(3, t, 1, 0))
				w.submit(BuyUpgradeCommand.make(0, t, 1, "up_unit_life"))
			60:
				w.submit(CastAbilityCommand.make(3, t, 1, 0, 6800, 2000))
		w.step()

func test_deterministic_and_seed_dependent() -> void:
	var a := _world(5)
	var b := _world(5)
	var c := _world(6)
	_script(a, 400)
	_script(b, 400)
	_script(c, 400)
	assert_eq(a.state_hash(), b.state_hash())
	assert_ne(a.state_hash(), c.state_hash())

func test_command_order_is_independent_of_submit_order() -> void:
	var a := _world()
	var b := _world()
	var c1 := BuyUnitCommand.make(0, 0, 1, "soldier", 2, 2)
	var c2 := BuyUnitCommand.make(1, 0, 1, "scout", 2, 3)
	var c3 := BuyUpgradeCommand.make(0, 0, 2, "up_income")
	for c in [c1, c2, c3]:
		a.submit(c)
	for c in [c3, c2, c1]:
		b.submit(c)
	a.run(250)
	b.run(250)
	assert_eq(a.state_hash(), b.state_hash())

func test_snapshot_roundtrip_and_resume() -> void:
	var a := _world(7)
	_script(a, 150)
	assert_true(a.units.size() > 0, "Einheiten unterwegs")
	var d: Dictionary = bytes_to_var(var_to_bytes(a.to_dict()))   # wie ueber das Netz
	var b := HeroWorld.from_dict(d, _rules.duplicate(true), _shop)
	assert_true(b != null)
	if b == null:
		return
	assert_eq(b.state_hash(), a.state_hash())
	for t in range(150, 500):
		if t == 200:
			for w in [a, b]:
				w.submit(BuyUnitCommand.make(1, t, 1, "golem", 2, 3))
				w.submit(CastAbilityCommand.make(2, t, 1, 1, 7500, 2400))
		a.step()
		b.step()
	assert_eq(b.state_hash(), a.state_hash(), "Snapshot laeuft identisch weiter")

func test_snapshot_rejects_garbage() -> void:
	var a := _world(7)
	_script(a, 100)
	var good := a.to_dict()
	var r := _rules.duplicate(true)
	assert_true(HeroWorld.from_dict(good, r, _shop) != null)
	var mutate := func(key: String, value) -> Dictionary:
		var d: Dictionary = good.duplicate(true)
		d[key] = value
		return d
	assert_true(HeroWorld.from_dict(mutate.call("players", [0, 0]), r, _shop) == null)
	assert_true(HeroWorld.from_dict(mutate.call("players", [0, 1, 2, 3, 4, 5, 6]), r, _shop) == null)
	assert_true(HeroWorld.from_dict(mutate.call("golds", [1]), r, _shop) == null)
	assert_true(HeroWorld.from_dict(mutate.call("lives", [999, 999]), r, _shop) == null)
	assert_true(HeroWorld.from_dict(mutate.call("elim", [0]), r, _shop) == null, "ausgeschieden ohne 0 Leben")
	assert_true(HeroWorld.from_dict(mutate.call("units", [[1]]), r, _shop) == null)
	assert_true(HeroWorld.from_dict(mutate.call("queues", [[0], [], [], []]), r, _shop) == null)
	assert_true(HeroWorld.from_dict(mutate.call("seed", "x"), r, _shop) == null)
	assert_true(HeroWorld.from_dict({}, r, _shop) == null)
	var bad: Dictionary = good.duplicate(true)
	bad["heroes"][0][3] = 99999999   # hp > max
	assert_true(HeroWorld.from_dict(bad, r, _shop) == null)
	bad = good.duplicate(true)
	bad["heroes"][0][1] = -50   # ausserhalb der Zone
	assert_true(HeroWorld.from_dict(bad, r, _shop) == null)
	bad = good.duplicate(true)
	bad["heroes"][0][8] = 9   # Rang zu hoch
	assert_true(HeroWorld.from_dict(bad, r, _shop) == null)

func test_mode_interface_and_hero_choice() -> void:
	var w := _mode.create_world(4) as HeroWorld
	assert_true(w.setup(_rules.duplicate(true), _shop))
	assert_eq(_mode.faction_options(_rules).size(), 4)
	assert_eq(_mode.resolve_factions([0, 1, 2, 3], {1: "ranger", 2: "nix"}, _rules), ["archmage", "ranger", "paladin", "ranger"])
	assert_true(w.set_factions([0, 1], ["ranger", "ranger"]))
	assert_eq(w.hero_of(0).def_idx, w.hero_ids.find("ranger"))
	assert_eq(w.hero_of(0).hp, 520)
	assert_true(not w.set_factions([0], ["gibt_es_nicht"]))
	assert_true(not w.set_factions([9], ["ranger"]))
	w.run(1)
	assert_true(not w.set_factions([0], ["paladin"]), "nur vor Tick 0")
	assert_eq(_mode.start_info_error({"rules": _rules, "players": [0, 1], "factions": ["ranger"]}) != "", true)
	assert_eq(_mode.start_info_error({"rules": _rules, "players": [0, 1], "factions": ["ranger", "paladin"]}), "")
	assert_eq(_mode.start_info_error({"rules": _rules, "players": [0, 1]}), "")
	assert_true(_mode.sample_command(1) is MoveHeroCommand)

func test_set_roster() -> void:
	var w := _world()
	w.set_roster([3, 1, 2, 0])
	assert_eq(w.players, [0, 1, 2, 3] as Array[int])
	w.set_roster([0])
	assert_eq(w.players, [0] as Array[int])
	assert_eq(w.team_count(), 1)
	w.set_roster([0, 1, 2, 3, 4, 5, 6])
	assert_eq(w.players, [0] as Array[int], "zu viele Spieler: ignoriert")
	w.run(1)
	w.set_roster([0, 1])
	assert_eq(w.players, [0] as Array[int], "nur vor Tick 0")
