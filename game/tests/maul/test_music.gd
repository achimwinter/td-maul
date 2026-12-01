extends "res://tests/test_case.gd"
## Musik im Maul-Modus: Streams vorhanden/loopend, nach Unlock (erste Nutzereingabe) laufen Musik und Wind,
## Busse nicht stumm und hoerbar. Hoeren (Klang, Pegel im Browser) kann nur ein Mensch.

func _audio():
	return Engine.get_main_loop().root.get_node("Audio")

func test_music_streams_loop() -> void:
	var a = _audio()
	for p in [a._music, a._ambience]:
		assert_true(p.stream is AudioStreamOggVorbis, "Stream geladen")
		assert_true(p.stream.loop, "Stream loopt")
		assert_eq(p.bus, &"Music")

func test_music_starts_after_input() -> void:
	var a = _audio()
	var ev := InputEventMouseButton.new()
	ev.pressed = true
	a._input(ev)
	assert_true(a.is_unlocked())
	assert_true(a._music.playing, "Musik laeuft nach erster Eingabe")
	assert_true(a._ambience.playing, "Wind laeuft nach erster Eingabe")
	a._music.stop()
	a._process(0.0)
	assert_true(a._music.playing, "Sicherheitsnetz startet gestoppten Loop neu")

func test_music_audible_defaults() -> void:
	var a = _audio()
	a._apply()
	for b in ["Master", "Music", "SFX"]:
		var i := AudioServer.get_bus_index(b)
		assert_true(i >= 0, b)
	assert_true(not AudioServer.is_bus_mute(AudioServer.get_bus_index("Master")) or a.is_muted())
	assert_true(a.MUSIC_DB >= 0.0 and a.get_volume("Music") >= 0.5)
