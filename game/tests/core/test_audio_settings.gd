extends "res://tests/test_case.gd"
## Reine Logik von Audio/Settings: Rate-Limiter, Settings-Persistenz, Event->Sound-Mapping, Dämpfung, Dateien vorhanden.

const TMP := "user://test_settings.cfg"

func _settings():
	var s = load("res://scripts/core/settings.gd").new()
	s.path = TMP
	return s

func _clean() -> void:
	if FileAccess.file_exists(TMP):
		DirAccess.remove_absolute(TMP)

func test_rate_limiter() -> void:
	var r := RateLimiter.new()
	assert_true(r.allow("a", 1.0, 0.5))
	assert_true(not r.allow("a", 1.2, 0.5))
	assert_true(r.allow("b", 1.2, 0.5))          # anderer Schlüssel unabhängig
	assert_true(r.allow("a", 1.5, 0.5))          # Intervall genau abgelaufen
	assert_true(not r.allow("a", 1.9, 0.5))
	r.reset()
	assert_true(r.allow("a", 1.9, 0.5))

func test_settings_defaults_and_clamp() -> void:
	_clean()
	var s = _settings()
	s.load_file()
	assert_eq(s.get_value("volume_master"), 0.8)
	assert_eq(s.get_value("screen_shake"), true)
	s.set_value("volume_sfx", 5.0, false)
	assert_eq(s.get_value("volume_sfx"), 1.0)
	s.set_value("volume_sfx", -1.0, false)
	assert_eq(s.get_value("volume_sfx"), 0.0)
	s.set_value("unbekannt", 1, false)
	assert_true(not s.values.has("unbekannt"))
	s.set_value("mute", "ja", false)             # falscher Typ wird ignoriert
	assert_eq(s.get_value("mute"), false)
	s.free()

func test_settings_persistence_roundtrip() -> void:
	_clean()
	var a = _settings()
	a.load_file()
	a.set_value("volume_music", 0.25)
	a.set_value("mute", true)
	a.set_value("reduce_effects", true)
	a.set_value("screen_shake", false)
	var b = _settings()
	b.load_file()
	assert_eq(b.get_value("volume_music"), 0.25)
	assert_eq(b.get_value("mute"), true)
	assert_eq(b.get_value("reduce_effects"), true)
	assert_eq(b.get_value("screen_shake"), false)
	assert_eq(b.get_value("volume_master"), 0.8)  # nicht gesetzt -> Default
	a.free()
	b.free()
	_clean()

func test_settings_ignores_corrupt_values() -> void:
	_clean()
	var cf := ConfigFile.new()
	cf.set_value("settings", "volume_master", "laut")
	cf.set_value("settings", "mute", 1)
	cf.save(TMP)
	var s = _settings()
	s.load_file()
	assert_eq(s.get_value("volume_master"), 0.8)
	assert_eq(s.get_value("mute"), true)
	s.free()
	_clean()

func test_event_to_sound_mapping() -> void:
	assert_eq(SoundMap.for_event({"type": "enemy_died"}), "enemy_die")
	assert_eq(SoundMap.for_event({"type": "enemy_reached_base"}), "base_hit")
	assert_eq(SoundMap.for_event({"type": "utility_produced", "kind": "gold"}), "coin")
	assert_eq(SoundMap.for_event({"type": "utility_produced", "kind": "exp"}), "exp")
	assert_eq(SoundMap.for_event({"type": "unbekannt"}), "")
	assert_eq(SoundMap.for_shot("area"), "shot_area")
	assert_eq(SoundMap.for_shot("single"), "shot_single")

func test_all_sounds_have_files_and_params() -> void:
	for name in SoundMap.SOUNDS:
		assert_true(ResourceLoader.exists(SoundMap.path_of(name)), name)
		var c: Dictionary = SoundMap.SOUNDS[name]
		for k in ["min_interval", "poly", "db", "pitch", "pos"]:
			assert_true(c.has(k), name + "." + k)

func test_distance_attenuation() -> void:
	assert_eq(SoundMap.attenuation_db(0.0), 0.0)
	assert_eq(SoundMap.attenuation_db(350.0), 0.0)
	assert_true(SoundMap.attenuation_db(900.0) < 0.0)
	assert_true(SoundMap.attenuation_db(900.0) > SoundMap.attenuation_db(1300.0))
	assert_eq(SoundMap.attenuation_db(1400.0), -INF)

func test_volume_to_db() -> void:
	assert_eq(SoundMap.volume_to_db(0.0), -80.0)
	assert_eq(SoundMap.volume_to_db(1.0), 0.0)
	assert_true(SoundMap.volume_to_db(0.5) < -5.9 and SoundMap.volume_to_db(0.5) > -6.1)
