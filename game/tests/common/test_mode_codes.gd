extends "res://tests/test_case.gd"
## Modus in Einladungscodes (ADR-0019, PR 6): ein Code traegt den Modus; ein Code eines anderen Modus wird mit
## verstaendlicher Meldung abgelehnt (statt Hash-Mismatch spaeter), Codes ohne Modus (alt) bleiben gueltig.

func _offer() -> Dictionary:
	return {"from": 1, "to": 2, "type": "offer", "sdp": "x", "ice": []}

func test_code_carries_mode_and_roundtrips() -> void:
	var a := CopyPasteSignaling.new()
	a.mode_id = "rogue"
	var got := []
	a.code_ready.connect(func(_to: int, code: String): got.append(code))
	a.send_signal(2, _offer())
	assert_eq(CopyPasteSignaling.decode(got[0])["mode"], "rogue")

func test_same_mode_accepted_foreign_mode_rejected_with_message() -> void:
	var host := CopyPasteSignaling.new()
	host.mode_id = "rogue"
	var codes := []
	host.code_ready.connect(func(_to: int, code: String): codes.append(code))
	host.send_signal(2, _offer())
	var same := CopyPasteSignaling.new()
	same.mode_id = "rogue"
	var recv := []
	same.signal_received.connect(func(from: int, _m: Dictionary): recv.append(from))
	assert_eq(same.submit_code(codes[0]), "")
	assert_eq(recv, [1])
	var other := CopyPasteSignaling.new()
	other.mode_id = "maul"
	var recv2 := []
	other.signal_received.connect(func(from: int, _m: Dictionary): recv2.append(from))
	var err := other.submit_code(codes[0])
	assert_true(err.contains("Rogue"), "Meldung nennt den Modus des Codes: " + err)
	assert_true(recv2.is_empty(), "kein Signal bei falschem Modus")

func test_code_without_mode_still_accepted() -> void:
	var old_code := CopyPasteSignaling.encode(_offer())
	var s := CopyPasteSignaling.new()
	s.mode_id = "maul"
	assert_eq(s.submit_code(old_code), "")

func test_garbage_mode_field_is_dropped() -> void:
	var m := _offer()
	m["mode"] = "x".repeat(100)
	assert_true(not CopyPasteSignaling.decode(CopyPasteSignaling.encode(m)).has("mode"))
	m["mode"] = 5
	assert_true(not CopyPasteSignaling.decode(CopyPasteSignaling.encode(m)).has("mode"))

func test_modes_have_titles_and_subtitles_in_csv() -> void:
	var f := FileAccess.open("res://locale/translations.csv", FileAccess.READ)
	var keys := {}
	f.get_csv_line()
	while not f.eof_reached():
		var r := f.get_csv_line()
		if r.size() >= 3:
			keys[r[0]] = true
	for id in ModeRegistry.ids():
		var m := ModeRegistry.get_mode(id)
		assert_true(keys.has(m.title_key), "Titel fehlt: %s" % m.title_key)
		assert_true(keys.has(m.subtitle_key), "Untertitel fehlt: %s" % m.subtitle_key)
