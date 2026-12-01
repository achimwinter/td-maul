extends "res://tests/test_case.gd"
## Grober Wächter fuer die Wegsuche (Web-Budget): ein Bau-Versuch = 4 BFS ueber 1600 Kacheln.
## Nur eine grosszuegige Obergrenze, kein knappes Gate.

func test_build_attempt_budget() -> void:
	var w := MazeUtil.world(1)
	var rng := RngStreams.new(3)
	var t0 := Time.get_ticks_usec()
	var n := 60
	for i in n:
		w.try_build(0, "single", Vector2i(rng.range_int("b", 40), rng.range_int("b", 40)))
	var avg := float(Time.get_ticks_usec() - t0) / n
	print("       bench: %.0f us pro Bau-Versuch" % avg)
	assert_true(avg < 20000.0, "Bau-Versuch im Mittel %.0f us" % avg)

func test_idle_ticks_do_not_recompute() -> void:
	var w := MazeUtil.world(1)
	MazeUtil.build(w, Vector2i(20, 20))
	var v := w.map.fields_version
	w.spawn_enemy(0, 100)
	w.run(400)
	assert_eq(w.map.fields_version, v)
