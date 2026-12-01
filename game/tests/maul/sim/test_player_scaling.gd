extends "res://tests/test_case.gd"
## Gegnerstaerke je Spielerzahl (Daten `wave.hp_per_player_permille`, optional): HP-Zuschlag je zusaetzlichem Roster-Spieler.

func _first_hp(extra: int, roster: Array, set_key := true) -> int:
	var r := MazeUtil.rules()
	r["wave"]["first_build_ticks"] = 10000000
	if set_key:
		r["wave"]["hp_per_player_permille"] = extra
	var w := SimWorld.new(5)
	assert_true(w.setup(r, MazeUtil.shop()))
	w.set_roster(roster)
	w.director._start_wave(w)
	return w.enemies[0].max_hp

func test_default_is_unscaled() -> void:
	var base := _first_hp(0, [0], false)
	assert_eq(_first_hp(0, [0, 1, 2, 3], false), base, "ohne Schluessel keine Skalierung")
	assert_eq(_first_hp(0, [0, 1, 2, 3]), base, "Wert 0 = keine Skalierung")

func test_hp_scales_with_roster_size() -> void:
	var base := _first_hp(0, [0])
	assert_eq(_first_hp(500, [0]), base, "Solo unveraendert")
	assert_eq(_first_hp(500, [0, 1]), base * 3 / 2, "+50 % bei zwei Spielern")
	assert_eq(_first_hp(500, [0, 1, 2, 3]), base * 5 / 2, "+150 % bei vier Spielern")

func test_scaling_is_deterministic_and_validated() -> void:
	assert_eq(_first_hp(250, [0, 1, 2]), _first_hp(250, [0, 1, 2]))
	var r := MazeUtil.rules()
	var shop := MazeUtil.shop()
	r["wave"]["hp_per_player_permille"] = -1
	assert_ne(SimWorld.data_error(r, shop), "")
	r["wave"]["hp_per_player_permille"] = 5001
	assert_ne(SimWorld.data_error(r, shop), "")
	r["wave"]["hp_per_player_permille"] = 250.5
	assert_ne(SimWorld.data_error(r, shop), "")
	r["wave"]["hp_per_player_permille"] = 250
	assert_eq(SimWorld.data_error(r, shop), "")

func test_content_hash_covers_scaling() -> void:
	var r := MazeUtil.rules()
	var shop := MazeUtil.shop()
	var h := SimWorld.content_hash_of(r, shop)
	r["wave"]["hp_per_player_permille"] = 250
	assert_ne(SimWorld.content_hash_of(r, shop), h)
