extends "res://tests/test_case.gd"
## Tutorial-Zustandsmaschine: reine Logik, beobachtet nur ein obs-Dictionary.

func _advance_to(m: TutorialModel, id: String) -> void:
	var guard := 0
	while String(m.current()["id"]) != id and guard < 50:
		if m.current()["kind"] == "info":
			m.advance()
		else:
			m.advance()
		guard += 1

func test_info_steps_wait_for_advance() -> void:
	var m := TutorialModel.new()
	assert_eq(String(m.current()["id"]), "welcome")
	assert_true(not m.update({"towers": 5}), "Info-Schritt darf nicht automatisch weiter")
	assert_eq(m.index, 0)
	m.advance()
	assert_eq(String(m.current()["id"]), "base")

func test_full_walkthrough() -> void:
	var m := TutorialModel.new()
	m.advance()   # welcome
	m.advance()   # base
	assert_eq(String(m.current()["id"]), "camera")
	assert_true(not m.update({}))
	assert_true(m.update({"cam_zoomed": true}))
	assert_eq(String(m.current()["id"]), "select_tower")
	m.update({"selected_item": "single", "tower_item": "single"})
	assert_eq(String(m.current()["id"]), "place_tower")
	m.update({"towers": 1})
	assert_eq(String(m.current()["id"]), "maze")
	m.advance()
	assert_eq(String(m.current()["id"]), "upgrade")
	m.advance()
	assert_eq(String(m.current()["id"]), "ready")
	assert_true(not m.update({"towers": 1}), "wartet auf Bereit")
	assert_true(m.update({"ready": true}))
	assert_eq(String(m.current()["id"]), "finish")
	assert_true(not m.finished)
	m.advance()
	assert_true(m.finished)

func test_state_already_satisfied_skips_ahead() -> void:
	# Spieler war schneller als der Text: mehrere Aktionsschritte erledigen sich in einem Update.
	var m := TutorialModel.new()
	_advance_to(m, "select_tower")
	m.update({"towers": 1})
	assert_eq(String(m.current()["id"]), "maze")

func test_skip_all_and_pace() -> void:
	var m := TutorialModel.new()
	m.skip_all()
	assert_true(m.finished and m.skipped)
	m.advance()   # nach Ende wirkungslos
	assert_true(m.finished)
	# Aktionen, die Commands brauchen, duerfen nicht pausiert laufen (Sim muss ticken)
	for s in TutorialModel.STEPS:
		if s["id"] in ["place_tower", "ready"]:
			assert_ne(int(s["pace"]), int(TutorialModel.Pace.PAUSE), String(s["id"]))

func test_every_step_has_text_and_translation() -> void:
	var old := TranslationServer.get_locale()
	for s in TutorialModel.STEPS:
		TranslationServer.set_locale("de")
		var de := TutorialModel.step_text(String(s["id"]))
		TranslationServer.set_locale("en")
		var en := TutorialModel.step_text(String(s["id"]))
		assert_true(de != "", String(s["id"]))
		assert_ne(de, en, "EN-Uebersetzung fehlt: %s" % s["id"])
	TranslationServer.set_locale(old)
