extends "res://tests/test_case.gd"
## #43: Dev-/Screenshot-Pfad nutzt Regel-Override statt die Welt zu beschreiben.

func test_start_with_rules_override() -> void:
	var r := RogueTestUtil.runner()
	r.start(5, {"start_gold": 600})
	assert_eq((r.sim as RogueSimWorld).gold, 600)
	assert_eq((r.sim as RogueSimWorld).rules["base_hp"], Registry.load_json("res://data/rogue/rules.json")["base_hp"])   # uebrige Regeln unveraendert
	var r2 := RogueTestUtil.runner()
	r2.start(5)
	assert_eq((r2.sim as RogueSimWorld).gold, Registry.load_json("res://data/rogue/rules.json")["start_gold"])
	assert_eq((r.sim as RogueSimWorld).map.base, (r2.sim as RogueSimWorld).map.base)   # gleicher Seed => gleiche Karte
	r.free()
	r2.free()
