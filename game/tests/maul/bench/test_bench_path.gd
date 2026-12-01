extends "res://tests/test_case.gd"
## Waechter fuer die Wegsuche (Web-Budget, #4). Messungen nativ/headless; im Web (single-threaded WASM) ist GDScript
## ca. 2-5x langsamer, daher gelten strenge Grenzen: Der Schnellpfad ist der Normalfall, die volle BFS der Worst-Case.

func _maze(seed_value := 1) -> SimWorld:
	var w := MazeUtil.world(seed_value)
	for y in [8, 14, 20, 26, 32]:
		var off := 0 if (y / 6) % 2 == 0 else 1
		for x in range(6 + off * 3, 34 + off * 3):
			if x < 40 and x % 7 != 3:
				MazeUtil.build(w, Vector2i(x, y))
	return w

## Mittlere us je Probe (`fields_if_blocked` auf wechselnden Kacheln, kein Cache-Treffer).
func _probe_avg(w: SimWorld, n: int) -> float:
	var rng := RngStreams.new(3)
	var t0 := Time.get_ticks_usec()
	for i in n:
		var c := Vector2i(rng.range_int("b", 40), rng.range_int("b", 40))
		w.map.fields_if_blocked(c)
		w.map.invalidate_probe()
	return float(Time.get_ticks_usec() - t0) / n

func test_build_attempt_budget() -> void:
	var w := MazeUtil.world(1)
	var rng := RngStreams.new(3)
	var t0 := Time.get_ticks_usec()
	var n := 60
	for i in n:
		w.try_build(0, "single", Vector2i(rng.range_int("b", 40), rng.range_int("b", 40)))
	var avg := float(Time.get_ticks_usec() - t0) / n
	print("       bench: %.0f us pro Bau-Versuch (offenes Feld, Schnellpfad)" % avg)
	assert_true(avg < 2000.0, "Bau-Versuch im Mittel %.0f us" % avg)

func test_worst_case_full_recompute_in_maze() -> void:
	var w := _maze()
	w.map.fast_path_enabled = false
	var avg := _probe_avg(w, 40)
	print("       bench: %.0f us pro Probe im Maze, volle BFS (Worst-Case, %d Tuerme)" % [avg, w.buildings.size()])
	assert_true(avg < 6000.0, "volle Probe im Mittel %.0f us" % avg)

func test_fast_path_is_cheaper_than_full() -> void:
	var w := _maze()
	var fast := _probe_avg(w, 80)
	var slow_w := _maze()
	slow_w.map.fast_path_enabled = false
	var slow := _probe_avg(slow_w, 80)
	print("       bench: Probe im Maze: %.0f us (Schnellpfad) vs %.0f us (voll)" % [fast, slow])
	assert_true(fast < slow, "Schnellpfad nicht schneller")
	assert_true(fast < 3000.0, "Probe mit Schnellpfad im Mittel %.0f us" % fast)

func test_idle_ticks_do_not_recompute() -> void:
	var w := MazeUtil.world(1)
	MazeUtil.build(w, Vector2i(20, 20))
	var v := w.map.fields_version
	w.spawn_enemy(0, 100)
	w.run(400)
	assert_eq(w.map.fields_version, v)
