extends "res://tests/test_case.gd"
## Kerntest für Koop (ADR-0004): gleicher Seed + gleiche Commands => identischer Zustand.

func _world(seed_value: int) -> RogueSimWorld:
	var r: Dictionary = Registry.load_json("res://data/rogue/rules.json")
	var w := RogueSimWorld.new(seed_value)
	w.setup(r)
	return w

func _run(seed_value: int, ticks: int) -> Array:
	var w := _world(seed_value)
	var cps := []
	for i in ticks:
		w.step()
		if i % 100 == 0:
			cps.append(w.state_hash())
	cps.append(w.state_hash())
	return cps

func test_two_runs_identical_100x100() -> void:
	assert_eq(_run(1234, 1500), _run(1234, 1500))

func test_seed_changes_outcome() -> void:
	assert_ne(_run(1, 400).back(), _run(2, 400).back())
