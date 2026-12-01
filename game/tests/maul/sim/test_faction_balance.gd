extends "res://tests/test_case.gd"
## Balancing-Kurzlauf je Fraktion (Paket E3, Issue #48): Maze-Bot, 6 Min Sim-Zeit, gleiche Seeds. Sanity-Grenzen,
## kein Feintuning: keine Fraktion verliert, keine ist um mehr als den Faktor 1,5 schwaecher als die staerkste.
## Die ausfuehrlichen Laeufe stehen in docs/design/BALANCE_FRAKTIONEN.md (tools/bot_runner.gd --faction=all).

const BotScript := preload("res://tools/bot.gd")
const FACTIONS := ["elves", "humans", "orcs", "undead"]
const TICKS := 6 * 60 * 20

func test_every_faction_survives_and_kills_comparably() -> void:
	var rules := MazeUtil.game_rules()
	var shop := MazeUtil.shop()
	var kills := {}
	for f in FACTIONS:
		var total := 0
		for sd in [1000, 1001]:
			var r: Dictionary = BotScript.play(rules.duplicate(true), shop, sd, "maze", TICKS, {}, f)
			assert_true(not r["lost"], "%s Seed %d verloren" % [f, sd])
			assert_true(r["lives"] >= rules["lives"] - 3, "%s Seed %d: Leben %d" % [f, sd, r["lives"]])
			assert_true(r["wave"] >= 4, "%s Seed %d: Welle %d" % [f, sd, r["wave"]])
			total += r["kills"]
		kills[f] = total
	var lo: int = kills.values().min()
	var hi: int = kills.values().max()
	assert_true(lo > 0 and hi * 2 <= lo * 3, "Kills je Fraktion zu verschieden: %s" % str(kills))
