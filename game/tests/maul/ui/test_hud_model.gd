extends "res://tests/test_case.gd"
## HUD-Modelle (reine Logik, headless): Texte/Zustaende aus dem Sim-Zustand, Vorschau des Bauens.

func _de() -> void:
	TranslationServer.set_locale("de")

func test_phase_wave_path_and_lives_texts() -> void:
	_de()
	var w := MazeUtil.default_world(2)
	assert_eq(HudModel.phase_text(w), "Bauphase: 60 s", "20 Ticks/s, 1200 Ticks Startphase")
	assert_eq(HudModel.wave_text(w), "Welle 0 / 50")
	assert_eq(HudModel.lives_text(w), "30 / 30")
	assert_eq(HudModel.path_text(w), "Weg: %d Felder" % w.map.path_length())
	w.run(1)
	assert_eq(HudModel.phase_text(w), "Bauphase: 60 s", "aufgerundet, nicht 59")

func test_wave_phase_text_after_ready() -> void:
	_de()
	var w := MazeUtil.default_world(2)
	w.set_roster([0])
	w.submit(ReadyCommand.make(0, 0, 1, true))
	w.step()
	assert_eq(HudModel.wave_text(w), "Welle 1 / 50")
	assert_true(HudModel.phase_text(w).begins_with("Welle läuft: "))

func test_gold_of_other_players_and_ready_state() -> void:
	_de()
	var w := MazeUtil.default_world(2)
	w.set_roster([0, 1, 2])
	var g: int = w.rules["start_gold"]
	assert_eq(HudModel.others_gold_text(w, 0), "S2: %d · S3: %d" % [g, g])
	var rs := HudModel.ready_state(w, 1)
	assert_true(rs["visible"] and not rs["pressed"])
	assert_eq(rs["text"], "Bereit (0/3)")
	w.try_ready(1, true)
	rs = HudModel.ready_state(w, 1)
	assert_true(rs["pressed"])
	assert_eq(rs["text"], "Bereit (1/3)")
	w.set_roster([0])
	assert_eq(HudModel.others_gold_text(w, 0), "", "Solo: keine Mitspieler")
	assert_eq(HudModel.ready_state(w, 0)["text"], "Bereit")
	assert_true(not HudModel.ready_state(w, 3)["visible"], "nicht in der Liste")

func test_ready_hidden_in_wave_phase() -> void:
	var w := MazeUtil.default_world(2)
	w.set_roster([0])
	w.try_ready(0, true)
	w.step()
	assert_true(not HudModel.ready_state(w, 0)["visible"])

func test_selection_and_refund() -> void:
	_de()
	var w := MazeUtil.world(4)
	var cell := Vector2i(20, 20)
	assert_true(MazeUtil.build(w, cell, "single", 1))
	var b := w.building_at(cell)
	assert_eq(HudModel.refund(w, b), 10, "50 % von 20")
	var own := HudModel.selection(w, b, 1)
	assert_true(own["can_sell"])
	assert_eq(own["sell_text"], "Verkaufen (+10 Gold)")
	assert_eq(own["text"], "Dein Turm: Einzelturm")
	var other := HudModel.selection(w, b, 0)
	assert_true(not other["can_sell"])
	assert_eq(other["text"], "Turm von Spieler 2: Einzelturm")

func test_over_state() -> void:
	_de()
	var w := MazeUtil.world(4)
	assert_eq(HudModel.over_state(w), "")
	w.lives = 0
	assert_eq(HudModel.over_state(w), "lost")
	assert_eq(HudModel.over_title("lost"), "Die Basis ist gefallen")
	w.lives = 5
	w.director.wave = int(w.rules["wave"]["win_wave"])
	assert_eq(HudModel.over_state(w), "won")
	assert_eq(HudModel.over_title("won"), "Sieg! Alle Wellen überstanden")

func test_preview_ok_reports_new_path() -> void:
	_de()
	var w := MazeUtil.world(3)
	var p := BuildPreview.evaluate(w, 0, "stone", Vector2i(20, 20))
	assert_true(p.ok and p.reason == "")
	assert_true(p.path.size() >= 2 and p.new_len == p.path.size() - 1 and p.old_len >= 0)
	assert_true(p.summary().begins_with("Weg"), p.summary())

func test_preview_reasons() -> void:
	_de()
	var w := MazeUtil.world(3, 5)   # nur 5 Gold: ein Stein kostet 10
	assert_eq(BuildPreview.evaluate(w, 0, "stone", w.map.spawn).reason, "zone")
	assert_eq(BuildPreview.evaluate(w, 0, "stone", Vector2i(-1, 5)).reason, "invalid")
	assert_eq(BuildPreview.evaluate(w, 0, "nix", Vector2i(20, 20)).reason, "invalid")
	var g := BuildPreview.evaluate(w, 0, "stone", Vector2i(20, 20))
	assert_eq(g.reason, "gold")
	assert_eq(g.missing_gold, 5)
	assert_eq(g.summary(), "Zu teuer: es fehlen 5 Gold.")
	assert_eq(BuildPreview.evaluate(w, 0, "single", Vector2i(20, 20)).reason, "gold", "Turm kostet Gold")
	assert_true(not g.ok and g.path.is_empty())
	var w2 := MazeUtil.world(3)
	assert_true(MazeUtil.build(w2, Vector2i(20, 20)))
	assert_eq(BuildPreview.evaluate(w2, 0, "stone", Vector2i(20, 20)).reason, "occupied")

func test_preview_blocked_when_path_closed() -> void:
	_de()
	var w := MazeUtil.world(3)
	# Senkrechte Mauer ueber die ganze Hoehe, bis auf die letzte Luecke: der letzte Stein wuerde den Weg schliessen
	var x := 20
	var last := -1
	for y in w.map.height:
		var c := Vector2i(x, y)
		if not w.map.is_buildable(c):
			continue
		if w.preview_build(0, "stone", c, true) != "":
			last = y
			break
		if not MazeUtil.build(w, c):
			last = y
			break
	assert_true(last >= 0, "irgendwann wird eine Kachel abgelehnt")
	var p := BuildPreview.evaluate(w, 0, "stone", Vector2i(x, last))
	assert_eq(p.reason, "blocked")
	assert_eq(p.summary(), "Der Weg darf nicht komplett versperrt werden.")
	assert_true(not p.ok)

func test_selection_upgrade_state() -> void:
	_de()
	var w := MazeUtil.world(3)
	w.submit(BuildCommand.make(0, 0, 1, "single", Vector2i(20, 20)))
	w.step()
	var b := w.building_at(Vector2i(20, 20))
	var info := HudModel.selection(w, b, 0)
	assert_true(info["can_upgrade"] and info["upgrade_enabled"])
	assert_eq(info["upgrade_text"], "Verbessern (%d Gold)" % w.shop_defs["single_2"]["cost"])
	assert_true(String(info["upgrade_tip"]).contains("Schaden"), "Vorschau der naechsten Stufe: %s" % info["upgrade_tip"])
	assert_true(not HudModel.selection(w, b, 1)["can_upgrade"], "fremder Turm")
	w.golds[0] = 0
	info = HudModel.selection(w, b, 0)
	assert_true(info["can_upgrade"] and not info["upgrade_enabled"])
	assert_true(String(info["upgrade_tip"]).contains("Zu teuer"))
	w.golds[0] = 100000
	w.submit(UpgradeCommand.make(0, w.tick, 2, Vector2i(20, 20)))
	w.step()
	w.submit(UpgradeCommand.make(0, w.tick, 3, Vector2i(20, 20)))
	w.step()
	assert_true(not HudModel.selection(w, w.building_at(Vector2i(20, 20)), 0)["can_upgrade"], "hoechste Stufe")

func test_reason_texts_exist_in_both_languages() -> void:
	for r in ["zone", "invalid", "occupied", "gold", "enemy", "blocked", "phase", "budget", "unavailable", "max", "locked"]:
		TranslationServer.set_locale("de")
		var de := BuildPreview.reason_text(r, 3)
		TranslationServer.set_locale("en")
		var en := BuildPreview.reason_text(r, 3)
		assert_true(de != "" and en != "", r)
		assert_ne(de, en, "EN fehlt: %s" % r)
	TranslationServer.set_locale("de")

func test_selection_offers_two_path_options_at_tier_two() -> void:
	_de()
	var w := MazeUtil.world(2, 100000)
	w.set_factions([0], ["elves"])
	var cell := Vector2i(20, 20)
	w.try_build(0, "elves_ranger", cell)
	w.try_upgrade(0, cell)
	var info := HudModel.selection(w, w.building_at(cell), 0)
	var opts: Array = info["options"]
	assert_eq(opts.size(), 2, "Pfadwahl: zwei Optionen")
	assert_eq(opts[0]["path"], "a")
	assert_eq(opts[1]["path"], "b")
	assert_true(String(opts[0]["text"]).begins_with("Pfad A:"), opts[0]["text"])
	assert_true(String(opts[1]["tip"]).contains("dauerhaft"))
	assert_true(opts[0]["enabled"] and opts[1]["enabled"])
	w.golds[0] = 0
	info = HudModel.selection(w, w.building_at(cell), 0)
	assert_true(not info["options"][0]["enabled"] and not info["options"][1]["enabled"])
	w.golds[0] = 100000
	w.try_upgrade(0, cell, "b")
	info = HudModel.selection(w, w.building_at(cell), 0)
	assert_eq(info["options"].size(), 1, "nach der Wahl nur noch ein Pfad")
	assert_eq(info["options"][0]["path"], "")

func test_master_tier_is_locked_with_reason_and_unlock_text() -> void:
	_de()
	var w := MazeUtil.world(2, 1000000)
	w.set_factions([0], ["elves"])
	var cell := Vector2i(20, 20)
	w.try_build(0, "elves_ranger", cell)
	w.try_upgrade(0, cell)
	w.try_upgrade(0, cell, "a")
	w.try_upgrade(0, cell)
	w.try_upgrade(0, cell)
	var info := HudModel.selection(w, w.building_at(cell), 0)
	var opt: Dictionary = info["options"][0]
	var d6: Dictionary = w.shop_defs["elves_ranger_6a"]
	assert_true(not opt["enabled"], "gesperrt: Knopf deaktiviert")
	assert_true(String(opt["text"]).contains("Gesperrt") and String(opt["text"]).contains("Welle %d" % int(d6["unlock_wave"])), opt["text"])
	var tip := String(opt["tip"])
	assert_true(tip.contains("Freischaltung: Welle %d + %d Kills mit diesem Turm" % [int(d6["unlock_wave"]), int(d6["unlock_kills"])]), tip)
	assert_true(tip.contains("jetzt 0"), tip)
	w.director.wave = int(d6["unlock_wave"])
	(w.building_at(cell) as Tower).kills = int(d6["unlock_kills"])
	info = HudModel.selection(w, w.building_at(cell), 0)
	assert_true(info["options"][0]["enabled"], "freigeschaltet")
	assert_true(not String(info["options"][0]["tip"]).contains("Gesperrt"))
	assert_true(ItemInfo.building_stats(w.building_at(cell)).contains("Kills mit diesem Turm"))

func test_master_effect_lines_and_overview() -> void:
	_de()
	var w := MazeUtil.world(2, 1000)
	var line := ItemInfo.effect_line(w.shop_defs["elves_vine_8a"])
	assert_true(line.contains("Aura"), line)
	assert_true(ItemInfo.effect_line(w.shop_defs["undead_reaper_8a"]).contains("Seelen-Ernte"))
	assert_true(ItemInfo.effect_line(w.shop_defs["humans_crossbow_8a"]).contains("Mehrfachschuss"))
	w.set_factions([0], ["elves"])
	assert_true(ItemInfo.path_overview(w, "elves_ranger").contains("Meisterstufen 6-8"))
	TranslationServer.set_locale("en")
	assert_true(ItemInfo.locked_text([{"kind": "wave", "need": 20, "have": 3}]).begins_with("Locked: Wave 20"))
	TranslationServer.set_locale("de")

func test_tower_look_tier_index_for_master_tiers() -> void:
	assert_eq(TowerLook.tier_index(1), 0)
	assert_eq(TowerLook.tier_index(3), 2)
	assert_eq(TowerLook.tier_index(5), 2, "Stufe 4/5 nutzen die Stufe-3-Optik")
	assert_eq(TowerLook.tier_index(6), 3)
	assert_eq(TowerLook.tier_index(7), 4)
	assert_eq(TowerLook.tier_index(8), 5)
	assert_true(TowerLook.tier_scale(8) > TowerLook.tier_scale(5))
	assert_ne(TowerLook.tier_tint({}, 8), TowerLook.tier_tint({}, 5))
