extends "res://tests/test_case.gd"
## Maze-Bot (tools/bot.gd): deterministisch, spielt nur ueber Commands, verlaengert den Weg.

const BotScript := preload("res://tools/bot.gd")
const TICKS := 5000   # ~4 Minuten, ~4 Wellen

func _play(strategy: String, run_seed: int, ticks := TICKS) -> Dictionary:
	return BotScript.play(Registry.load_json("res://data/maul/rules.json"), Registry.load_dir("res://data/maul/shop"), run_seed, strategy, ticks)

func test_bot_is_deterministic() -> void:
	var a := _play("maze", 1003)
	var b := _play("maze", 1003)
	assert_eq(a["hash"], b["hash"], "gleicher Seed + Bot => gleicher Hash")
	assert_ne(_play("maze", 1004)["hash"], a["hash"])

func test_maze_bot_builds_a_longer_path_than_idle() -> void:
	var rules: Dictionary = Registry.load_json("res://data/maul/rules.json")
	rules["start_gold"] = 2000
	var maze := BotScript.play(rules, Registry.load_dir("res://data/maul/shop"), 1003, "maze", 2400)
	var idle := _play("idle", 1003, 2400)
	assert_true(maze["towers"] > 50, "Tuerme: %d" % maze["towers"])
	assert_true(maze["path_len"] > idle["path_len"] + 40, "Weg %d vs %d" % [maze["path_len"], idle["path_len"]])
	assert_true(maze["kills"] > 0, "Kills %d" % maze["kills"])
	assert_true(maze["lives"] >= idle["lives"], "Maze-Bot verliert nicht mehr Leben als gar nichts tun")

func test_maze_bot_beats_doing_nothing_over_many_waves() -> void:
	var rules: Dictionary = Registry.load_json("res://data/maul/rules.json")
	rules["start_gold"] = 800
	var idle := BotScript.play(rules.duplicate(true), Registry.load_dir("res://data/maul/shop"), 7, "idle", 20 * 60 * 6)
	var maze := BotScript.play(rules, Registry.load_dir("res://data/maul/shop"), 7, "maze", 20 * 60 * 6)
	assert_true(maze["lives"] > idle["lives"], "Leben %d vs %d" % [maze["lives"], idle["lives"]])

func test_random_bot_runs_without_errors() -> void:
	var r := _play("random", 5, 3000)
	assert_true(r["path_len"] > 0)

func test_bot_never_breaks_the_path() -> void:
	var w := SimWorld.new(9)
	w.setup(Registry.load_json("res://data/maul/rules.json"), Registry.load_dir("res://data/maul/shop"))
	var bot := BotScript.new(w, "maze", 3)
	for t in 3000:
		if t % 10 == 0:
			bot.decide()
		w.step()
		if t % 100 == 0:
			assert_true(w.map.path_exists(), "Tick %d" % t)

func test_bot_prices_match_sim() -> void:
	var w := SimWorld.new(1000)
	w.setup(Registry.load_json("res://data/maul/rules.json"), Registry.load_dir("res://data/maul/shop"))
	var bot := BotScript.new(w, "maze", 1)
	assert_eq(bot.stone_id(), "stone")
	assert_eq(w.price_of("stone"), 10)

func test_bot_uses_draw_keep_and_combine_via_commands() -> void:
	var w := SimWorld.new(1001)
	w.setup(Registry.load_json("res://data/maul/rules.json"), Registry.load_dir("res://data/maul/shop"))
	var bot := BotScript.new(w, "maze", 5)
	var seen := {}
	for t in 20 * 60 * 14:
		if t % 10 == 0:
			bot.decide()
		w.step()
		for ev in w.events:
			seen[ev["type"]] = int(seen.get(ev["type"], 0)) + 1
		if w.is_over():
			break
	assert_true(seen.get("tower_built", 0) > 10, "gebaut: %s" % str(seen))
	assert_true(seen.get("tower_kept", 0) >= 2, "behalten: %s" % str(seen))
	assert_true(seen.get("tower_stoned", 0) >= 4, "Steine: %s" % str(seen))
	assert_true(seen.get("tower_combined", 0) >= 1, "kombiniert: %s" % str(seen))
	assert_true(w.map.path_exists())
