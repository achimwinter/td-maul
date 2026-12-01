extends "res://tests/test_case.gd"
## `bot_runner --set=...` darf bei unbekannten Schluesseln keinen stillen neuen Key anlegen (#146).

var _runner: GDScript = load("res://tools/rogue/bot_runner.gd")

func _data() -> Array:
	return [Registry.load_json("res://data/rogue/rules.json"), Registry.load_dir("res://data/rogue/shop")]

func test_set_changes_existing_values() -> void:
	var d := _data()
	assert_eq(_runner._apply_set(d[0], d[1], "wave.hp0=77"), "")
	assert_eq(d[0]["wave"]["hp0"], 77)
	assert_eq(_runner._apply_set(d[0], d[1], "single.damage=9"), "")
	assert_eq(d[1]["single"]["damage"], 9)
	var id: String = d[0]["levelup"]["options"][0]["id"]
	assert_eq(_runner._apply_set(d[0], d[1], "levelup.%s.amount=5" % id), "")
	assert_eq(d[0]["levelup"]["options"][0]["amount"], 5)
	assert_eq(_runner._apply_set(d[0], d[1], "start_gold=1"), "")
	assert_eq(d[0]["start_gold"], 1)

func test_set_rejects_unknown_keys_without_creating_them() -> void:
	var d := _data()
	var before := JSON.stringify(d[0]) + JSON.stringify(d[1])
	for kv in ["wave.hp_growth_permile=1", "wave.nope.x=1", "nope=3", "single.dmg=1", "levelup.gibts_nicht.amount=1",
			"levelup.%s.bogus=1" % d[0]["levelup"]["options"][0]["id"], "wave.hp0", "wave.hp0=abc", "wave.hp0=1=2"]:
		assert_ne(_runner._apply_set(d[0], d[1], kv), "", kv)
	assert_eq(JSON.stringify(d[0]) + JSON.stringify(d[1]), before, "keine stille Aenderung/neue Keys")
