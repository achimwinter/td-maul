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
	assert_eq(HudModel.others_gold_text(w, 0), "S2: 100 · S3: 100")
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
	w.hands[0] = ["single"]
	assert_eq(BuildPreview.evaluate(w, 0, "single", Vector2i(20, 20)).reason, "", "Handkarte kostet kein Gold")
	assert_eq(BuildPreview.evaluate(w, 0, "area", Vector2i(20, 20)).reason, "nohand")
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

func test_hand_groups_and_draw_text() -> void:
	_de()
	var w := MazeUtil.world(3)
	w.hands[0] = ["single", "area", "single", "slow", "single"]
	var g := HudModel.hand_groups(w, 0)
	assert_eq(g, [{"id": "single", "count": 3}, {"id": "area", "count": 1}, {"id": "slow", "count": 1}])
	assert_true(HudModel.draw_text(w, 0).begins_with("Deine Hand"))
	w.hands[0] = []
	assert_eq(HudModel.draw_text(w, 0), "")
	w.hands[0] = ["single"]
	w.submit(BuildCommand.make(0, 0, 1, "single", Vector2i(20, 20)))
	w.step()
	assert_true(HudModel.draw_text(w, 0).begins_with("Wähle einen platzierten Turm"))
	var b := w.building_at(Vector2i(20, 20))
	var info := HudModel.selection(w, b, 0)
	assert_true(info["can_keep"] and not info["can_combine"])
	w.submit(KeepCommand.make(0, w.tick, 2, Vector2i(20, 20)))
	w.step()
	info = HudModel.selection(w, b, 0)
	assert_true(not info["can_keep"])
	w.try_build(0, "single", Vector2i(21, 20))
	assert_true(HudModel.selection(w, b, 0)["can_combine"], "zweiter gleicher Turm vorhanden")
	assert_eq(HudModel.combine_partners(w, b), [Vector2i(21, 20)] as Array[Vector2i])

func test_reason_texts_exist_in_both_languages() -> void:
	for r in ["zone", "invalid", "occupied", "gold", "enemy", "blocked", "phase", "budget", "nohand", "pending", "mismatch", "max"]:
		TranslationServer.set_locale("de")
		var de := BuildPreview.reason_text(r, 3)
		TranslationServer.set_locale("en")
		var en := BuildPreview.reason_text(r, 3)
		assert_true(de != "" and en != "", r)
		assert_ne(de, en, "EN fehlt: %s" % r)
	TranslationServer.set_locale("de")
