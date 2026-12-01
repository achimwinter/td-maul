extends "res://tests/test_case.gd"
## Grober Performance-Wächter (#39): kein knappes CI-Gate, nur eine großzügige Obergrenze,
## die O(Türme x Entities)-Rückfälle (vorher ~4,7 ms/Tick bei diesem Szenario) bemerkt.

func test_tick_budget_300_towers_wave_30() -> void:
	var r := RogueBench.run(7, 300, 30, 100, 300)
	print("       bench: %d Gegner, %d Türme, %.0f us/Tick (max %.0f)" % [r["enemies"], r["towers"], r["avg_us"], r["max_us"]])
	assert_true(r["towers"] >= 250, "genug Bauplätze")
	assert_true(r["enemies"] > 50, "Last vorhanden")
	assert_true(r["avg_us"] < 15000.0, "Tick im Mittel %.0f us" % r["avg_us"])
