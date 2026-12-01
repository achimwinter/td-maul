extends "res://tests/test_case.gd"
## Grober Performance-Wächter (#39): kein knappes CI-Gate, nur eine großzügige Obergrenze,
## die O(Türme x Entities)-Rückfälle (vorher ~4,7 ms/Tick bei diesem Szenario) bemerkt.

func test_tick_budget_200_towers_150_enemies() -> void:
	var r := Bench.run(7, 200, 150, 100, MazeUtil.rules())
	print("       bench: %d Gegner, %d Türme, %.0f us/Tick (max %.0f)" % [r["enemies"], r["towers"], r["avg_us"], r["max_us"]])
	assert_true(r["towers"] >= 150, "genug Bauplätze: %d" % r["towers"])
	assert_true(r["enemies"] > 100, "Last vorhanden")
	assert_true(r["avg_us"] < 15000.0, "Tick im Mittel %.0f us" % r["avg_us"])
