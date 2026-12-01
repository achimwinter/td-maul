extends "res://tests/test_case.gd"
## Musik im Maul-Modus (Autoload `Audio` ist im Test-Runner nicht ansprechbar, daher Daten/Konstanten):
## Streams vorhanden und loopbar, hoerbare Standardpegel, Busse. Klang/Pegel im Browser kann nur ein Mensch pruefen.

## audio.gd referenziert Autoloads und kompiliert im Runner nicht: Konstanten per Textsuche lesen.
func _c() -> Dictionary:
	var txt := FileAccess.get_file_as_string("res://scripts/audio/audio.gd")
	var out := {"BUSES": ["Master", "Music", "SFX"]}
	for key in ["MUSIC_PATH", "AMBIENCE_PATH", "MUSIC_DB"]:
		var re := RegEx.create_from_string("const %s := (.+)" % key)
		var m := re.search(txt)
		assert_true(m != null, key + " in audio.gd")
		if m != null:
			var v := m.get_string(1).strip_edges()
			out[key] = v.trim_prefix('"').trim_suffix('"') if v.begins_with('"') else float(v)
	return out

func test_music_streams_load_and_loop() -> void:
	for path in [_c()["MUSIC_PATH"], _c()["AMBIENCE_PATH"]]:
		var s := load(path) as AudioStreamOggVorbis
		assert_true(s != null, "Stream laedt: " + path)
		if s != null:
			s.loop = true
			assert_true(s.loop and s.get_length() > 10.0, "Loop, Laenge: " + path)

func test_music_audible_defaults() -> void:
	# Effektiver Pegel (ohne Stream-Eigenpegel ca. -19 dBFS): Player + Music-Bus + Master nicht unter -12 dB.
	var db: float = float(_c()["MUSIC_DB"]) + SoundMap.volume_to_db(0.8) + SoundMap.volume_to_db(0.8)
	assert_true(db > -6.0, "Musik-Gesamtgain %.1f dB" % db)
	assert_true(float(_c()["MUSIC_DB"]) >= 0.0)
	var d: Dictionary = load("res://scripts/core/settings.gd").get_script_constant_map()["DEFAULTS"]
	assert_true(float(d["volume_music"]) >= 0.7 and not bool(d["mute"]))
	assert_true(_c().has("MUSIC_DB"))
