extends "res://tests/test_case.gd"
## Schwierigkeit (ADR-0024, Platzhalterwerte): Datengrenzen und Balance-Sanity. Die vollstaendige Messung (3+ Seeds, alle Fraktionen,
## Solo/Koop, 90 Min) steht in docs/design/BALANCE_FRAKTIONEN.md (tools/bot_runner.gd); hier nur schnelle Sicherungen.

const BotScript := preload("res://tools/bot.gd")

func test_difficulty_data_is_in_the_hardened_band() -> void:
	var r := MazeUtil.game_rules()
	var w: Dictionary = r["wave"]
	assert_true(int(w["hp_growth_permille"]) >= 1150 and int(w["hp_growth_permille"]) <= 1300, "HP-Wachstum im vorgesehenen Band")
	assert_true(int(w["hp_per_player_permille"]) >= 300, "Koop-Staerke je Zusatzspieler")
	var by_id := {}
	for t in r["enemy_types"]:
		by_id[t["id"]] = t
	assert_true(int(by_id["armored"]["armor_permille"]) >= 500, "gepanzerte Gegner mit mehr Ruestung")
	assert_true(int(by_id["boss"]["hp_permille"]) >= 20000, "staerkere Bosse")
	assert_true(int(by_id["air"]["hp_permille"]) >= int(by_id["normal"]["hp_permille"]), "Flieger sind nicht mehr schwaecher als normale Gegner")
	assert_true(int(by_id["normal"]["speed"]) > 1000, "Gegner sind schneller als 1 Kachel/s")
	assert_eq(SimWorld.data_error(r, MazeUtil.shop()), "")

func test_bots_do_not_win_early() -> void:
	var rules := MazeUtil.game_rules()
	rules["players"] = 1
	var shop := MazeUtil.shop()
	var maze: Dictionary = BotScript.play(rules.duplicate(true), shop, 1000, "maze", 25 * 60 * 20, {}, "elves")
	var rnd: Dictionary = BotScript.play(rules.duplicate(true), shop, 1000, "random", 25 * 60 * 20, {}, "elves")
	assert_true(not maze["won"], "Welle 50 ist in 25 Min nicht zu schaffen")
	assert_true(maze["wave"] >= 15, "Maze-Bot ist nicht chancenlos (Welle %d)" % maze["wave"])
	assert_true(not rnd["won"], "Zufalls-Bot gewinnt nicht in 25 Min")
