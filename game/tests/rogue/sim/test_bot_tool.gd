extends "res://tests/test_case.gd"
## Balancing-Bot (tools/bot.gd): deterministisch und mit sinnvoller Platzierung (Regression Seed 1003).
## Seed 1003 hat eine kurze Strasse (23 Kacheln); frueher setzte der Bot alle Tuerme an die langen Strassen
## und verlor vor Welle 10 (towers_first/upgrade_heavy/random).

const BotScript := preload("res://tools/rogue/bot.gd")
const TICKS := 8000   # ~6,7 Minuten, ~13 Wellen

func _play(strategy: String, run_seed: int) -> Dictionary:
	return BotScript.play(Registry.load_json("res://data/rogue/rules.json"), Registry.load_dir("res://data/rogue/shop"), run_seed, strategy, TICKS)

func test_bot_is_deterministic() -> void:
	var a := _play("balanced", 1003)
	var b := _play("balanced", 1003)
	assert_eq(a["hash"], b["hash"], "gleicher Seed + Bot => gleicher Hash")

func test_short_road_seed_survives_early_game() -> void:
	for s in ["towers_first", "upgrade_heavy"]:
		var r := _play(s, 1003)
		assert_true(r["capped"], "%s: verloren in Welle %d" % [s, r["wave"]])
		assert_eq(r["first_leak"], -1, "%s: Leck in Welle %d" % [s, r["first_leak"]])

func test_bot_prices_match_sim() -> void:
	var w := RogueSimWorld.new(1000)
	w.setup(Registry.load_json("res://data/rogue/rules.json"), Registry.load_dir("res://data/rogue/shop"))
	var bot := BotScript.new(w, "balanced", 1)
	assert_eq(bot._buy_cost("single"), w.price_of("single"))
	bot._pending_buy("single")
	var first := w.price_of("single")
	assert_true(bot._buy_cost("single") > first, "ausstehender Kauf erhoeht den geschaetzten Preis")
