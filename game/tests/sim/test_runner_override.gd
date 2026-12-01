extends "res://tests/test_case.gd"
## #43: Dev-/Screenshot-Pfad nutzt Regel-Override statt die Welt zu beschreiben.

func test_start_with_rules_override() -> void:
	var r := LevelRunner.new()
	r.start(5, {"start_gold": 600})
	assert_eq(r.world.gold, 600)
	assert_eq(r.world.rules["base_hp"], 25)   # uebrige Regeln unveraendert
	var r2 := LevelRunner.new()
	r2.start(5)
	assert_eq(r2.world.gold, 50)
	assert_eq(r.world.map.base, r2.world.map.base)   # gleicher Seed => gleiche Karte
	r.free()
	r2.free()
