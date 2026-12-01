extends "res://tests/test_case.gd"
## RogueTutorial-Zustandsmaschine: reine Logik, beobachtet nur ein obs-Dictionary.

func _advance_to(m: RogueTutorialModel, id: String) -> void:
	var guard := 0
	while String(m.current()["id"]) != id and guard < 50:
		if m.current()["kind"] == "info":
			m.advance()
		else:
			m.advance()
		guard += 1

func test_info_steps_wait_for_advance() -> void:
	var m := RogueTutorialModel.new()
	assert_eq(String(m.current()["id"]), "welcome")
	assert_true(not m.update({"towers": 5, "pending_choices": 2}), "Info-Schritt darf nicht automatisch weiter")
	assert_eq(m.index, 0)
	m.advance()
	assert_eq(String(m.current()["id"]), "base")

func test_full_walkthrough() -> void:
	var m := RogueTutorialModel.new()
	m.advance()   # welcome
	m.advance()   # base
	assert_eq(String(m.current()["id"]), "camera")
	assert_true(not m.update({}))
	assert_true(m.update({"cam_zoomed": true}))
	assert_eq(String(m.current()["id"]), "select_tower")
	m.update({"selected_item": "single", "tower_item": "single"})
	assert_eq(String(m.current()["id"]), "place_tower")
	m.update({"towers": 1})
	assert_eq(String(m.current()["id"]), "upgrade_select")
	m.update({"towers": 1, "selected_is_tower": true})
	assert_eq(String(m.current()["id"]), "upgrade_buy")
	m.update({"towers": 1, "max_upgrade_level": 1})
	assert_eq(String(m.current()["id"]), "utility")
	m.update({"utilities": 1})
	assert_eq(String(m.current()["id"]), "wave")
	m.advance()
	assert_eq(String(m.current()["id"]), "levelup_wait")
	m.update({"pending_choices": 1})
	assert_eq(String(m.current()["id"]), "levelup_choose")
	assert_true(not m.update({"pending_choices": 1}))
	m.update({"pending_choices": 0, "level": 2})
	assert_eq(String(m.current()["id"]), "finish")
	assert_true(not m.finished)
	m.advance()
	assert_true(m.finished)

func test_state_already_satisfied_skips_ahead() -> void:
	# Spieler war schneller als der Text: mehrere Aktionsschritte erledigen sich in einem Update.
	var m := RogueTutorialModel.new()
	_advance_to(m, "select_tower")
	m.update({"towers": 1, "max_upgrade_level": 1, "utilities": 1, "selected_is_tower": true})
	assert_eq(String(m.current()["id"]), "wave")

func test_skip_all_and_pace() -> void:
	var m := RogueTutorialModel.new()
	m.skip_all()
	assert_true(m.finished and m.skipped)
	m.advance()   # nach Ende wirkungslos
	assert_true(m.finished)
	# Aktionen, die Commands brauchen, duerfen nicht pausiert laufen (Sim muss ticken)
	for s in RogueTutorialModel.STEPS:
		if s["id"] in ["place_tower", "upgrade_select", "upgrade_buy", "utility", "levelup_choose"]:
			assert_ne(int(s["pace"]), int(RogueTutorialModel.Pace.PAUSE), String(s["id"]))

func test_every_step_has_text_and_translation() -> void:
	var old := TranslationServer.get_locale()
	for s in RogueTutorialModel.STEPS:
		TranslationServer.set_locale("de")
		var de := RogueTutorialModel.step_text(String(s["id"]))
		TranslationServer.set_locale("en")
		var en := RogueTutorialModel.step_text(String(s["id"]))
		assert_true(de != "", String(s["id"]))
		assert_ne(de, en, "EN-Uebersetzung fehlt: %s" % s["id"])
	TranslationServer.set_locale(old)
