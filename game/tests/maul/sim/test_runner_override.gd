extends "res://tests/test_case.gd"
## #43: Dev-/Screenshot-Pfad nutzt Regel-Override statt die Welt zu beschreiben.

func test_start_with_rules_override() -> void:
	var r := LevelRunner.new()
	r.start(5, {"start_gold": 600})
	assert_eq((r.sim as SimWorld).gold_of(0), 600)
	assert_eq((r.sim as SimWorld).rules["lives"], MazeUtil.rules()["lives"])   # uebrige Regeln unveraendert
	var r2 := LevelRunner.new()
	r2.start(5)
	assert_eq((r2.sim as SimWorld).gold_of(0), MazeUtil.rules()["start_gold"])
	assert_eq((r.sim as SimWorld).map.checkpoints, (r2.sim as SimWorld).map.checkpoints)   # gleicher Seed => gleiche Karte
	r.free()
	r2.free()
